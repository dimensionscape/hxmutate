package hxmutate.runner;

import hxmutate.UtestHook;
import hxmutate.rt.Env;
import hxmutate.rt.TestPick;
import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.CoverageFile.CoverageData;
import hxmutate.runner.Exec.ExecResult;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.TestClock.TestLimits;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** What the baseline saw of one test: its time and the mutants (ids) it reached. **/
typedef TestReach = {
	name:String,
	seconds:Float,
	ids:Array<String>
}

/** What the baseline saw of the whole run. **/
typedef Observed = {
	tests:Array<TestReach>,
	/** The ids of the mutants reached outside tests. **/
	outside:Array<String>,
	/** Class name => the classes it depends on (`@:depends`), for the classes that have any. **/
	depends:Map<String, Array<String>>,
	/** The seconds the baseline took in all. **/
	baselineSeconds:Float
}

/** How one mutant is run: with the tests of `patterns`, or with every test. **/
typedef Choice = {
	/** Every test: no test can be said to reach the mutant. **/
	all:Bool,
	/** The mutant is not run (`ignoreStatic`). **/
	ignored:Bool,
	/** The lines of the tests file (`TestPick`): classes as `pack.Class.*`, methods as `pack.Class.method`. **/
	patterns:Array<String>,
	/** The baseline seconds of the tests the run executes, the classes they depend on included. **/
	seconds:Float,
	/** The tests that reach the mutant. **/
	reachedBy:Array<String>
}

/** What follows a run stopped at its limit (`time.md`, "One long try for a timeout"). **/
enum OnStop {
	/** One more run with three times the limit; it decides. **/
	Retry;
	/** Nothing: the run is a `Timeout`, which the check alone decides. **/
	Accept;
	/** One run only, with three times the limit. **/
	Long;
}

/** What `Mutants.run` needs to run each mutant with the tests it was given. **/
typedef Selected = {
	choices:Map<String, Choice>,
	observed:Observed,
	cfg:Settings,
	/** The observed tests that `tests` picks, by class (`restrict`); null when `tests` is empty. **/
	picked:Null<Map<String, Array<String>>>
}

/**
	Test selection: which tests each mutant runs (`coverage.md`, "Test selection", "Code that runs
	outside tests"), how long that may take, and the run itself, which is never a verdict when it
	ran no test. The tests come from the baseline's coverage; the runtime side is `rt/UtestAdapter`.
**/
class Selection {
	/**
		The selection for a run with `perTest`, or null when there is none: another analysis, or no framework hxmutate
		knows (then it prints that `perTest` works as `"all"`). Says how many mutants are reached only outside tests.
	**/
	public static function prepare(plan:PlanData, cfg:Settings, built:Built, data:Null<CoverageData>, baselineSeconds:Float, depends:Map<String, Array<String>>, print:String->Void):Null<Selected> {
		if (cfg.coverageAnalysis != "perTest")
			return null;
		if (data == null || data.tests.length == 0 || !FileSystem.exists(plan.workDir + "/" + UtestHook.FRAMEWORK)) {
			print('hxmutate: no test framework found: coverageAnalysis is "all"');
			return null;
		}
		var observed = observe(built, data, depends, baselineSeconds);
		var ids = [for (m in built.mutants) if (!m.excluded) m.id];
		var choices = choose(observed, ids, cfg.testSelection == "method", cfg.ignoreStatic);
		var picked = pickedBy(observed, cfg.tests);
		restrict(choices, observed, picked);
		var outside = outsideOnly(choices);
		if (outside > 0)
			print(outsideLine(outside, cfg.ignoreStatic));
		return {choices: choices, observed: observed, cfg: cfg, picked: picked};
	}

	/** The coverage file's build indices, turned into mutant ids through the manifest. **/
	public static function observe(built:Built, data:CoverageData, depends:Map<String, Array<String>>, baselineSeconds:Float):Observed {
		var idOf = new Map<Int, String>();
		for (m in built.mutants)
			if (!m.excluded && m.index >= 0)
				idOf.set(m.index, m.id);
		function ids(marks:Array<Int>):Array<String>
			return [for (i in marks) if (idOf.exists(i)) idOf.get(i)];
		return {
			tests: [for (t in data.tests) {name: t.name, seconds: t.seconds, ids: ids(t.marks)}],
			outside: ids(data.outside),
			depends: depends,
			baselineSeconds: baselineSeconds
		};
	}

	/** The number of `built`'s mutants that `ignoreStatic` leaves out of the run. **/
	public static function ignoredCount(selected:Null<Selected>, built:Built):Int {
		var n = 0;
		if (selected != null)
			for (m in built.mutants) {
				var c = selected.choices.get(m.id);
				if (c != null && c.ignored)
					n++;
			}
		return n;
	}

	/** The name of a test's class: `math.Vector2Test` of `math.Vector2Test.testAdd`. **/
	public static function classOf(test:String):String {
		return test.substr(0, test.lastIndexOf("."));
	}

	/**
		A choice for each mutant of `ids` that something reaches; one that nothing reaches has none
		(it is `NoCoverage`). `byMethod` selects test methods, else test classes.
	**/
	public static function choose(reach:Observed, ids:Array<String>, byMethod:Bool, ignoreStatic:Bool):Map<String, Choice> {
		var reaching = new Map<String, Array<String>>();
		for (t in reach.tests)
			for (id in t.ids) {
				var l = reaching.get(id);
				if (l == null)
					reaching.set(id, l = []);
				if (l.indexOf(t.name) < 0)
					l.push(t.name);
			}
		var outside = [for (id in reach.outside) id => true];
		var classSeconds = new Map<String, Float>();
		var seconds = new Map<String, Float>();
		for (t in reach.tests) {
			seconds.set(t.name, t.seconds);
			var c = classOf(t.name);
			classSeconds.set(c, (classSeconds.exists(c) ? classSeconds.get(c) : 0.0) + t.seconds);
		}

		var choices = new Map<String, Choice>();
		for (id in ids) {
			var names = reaching.get(id);
			if (names == null) {
				if (!outside.exists(id))
					continue;
				choices.set(id, {all: true, ignored: ignoreStatic, patterns: [], seconds: reach.baselineSeconds, reachedBy: []});
				continue;
			}
			names.sort(compare);
			var classes:Array<String> = [];
			for (n in names)
				if (classes.indexOf(classOf(n)) < 0)
					classes.push(classOf(n));
			var patterns = byMethod ? names.copy() : [for (c in classes) c + ".*"];
			// The classes the run executes whole: a selected class's, and what it depends on.
			var whole = byMethod ? [] : classes.copy();
			var time = 0.0;
			if (byMethod)
				for (n in names)
					time += seconds.get(n);
			for (d in dependencies(classes, reach)) {
				whole.push(d);
				patterns.push(d + ".*");
			}
			for (c in whole)
				time += classSeconds.exists(c) ? classSeconds.get(c) : 0.0;
			choices.set(id, {all: false, ignored: false, patterns: patterns, seconds: time, reachedBy: names});
		}
		return choices;
	}

	/** The classes that `classes` depend on (`@:depends`), through any number of steps, less `classes` themselves. **/
	static function dependencies(classes:Array<String>, reach:Observed):Array<String> {
		var found:Array<String> = [];
		var todo = classes.copy();
		while (todo.length > 0) {
			var deps = reach.depends.get(todo.pop());
			if (deps == null)
				continue;
			for (d in deps)
				if (classes.indexOf(d) < 0 && found.indexOf(d) < 0) {
					found.push(d);
					todo.push(d);
				}
		}
		return found;
	}

	/**
		The choice that runs the class of `test` whole, whatever `testSelection` is, with the classes it depends on: how a
		kill by `test` is confirmed (`Load.confirm`). As for every choice, only the tests that `tests` picks run.
	**/
	public static function classOnly(test:String, selected:Selected):Choice {
		var classes = [classOf(test)];
		classes = classes.concat(dependencies(classes, selected.observed));
		var seconds = 0.0;
		for (t in selected.observed.tests)
			if (classes.indexOf(classOf(t.name)) >= 0)
				seconds += t.seconds;
		var choice:Choice = {all: false, ignored: false, patterns: [for (c in classes) c + ".*"], seconds: seconds, reachedBy: []};
		restrict([choice], selected.observed, selected.picked);
		return choice;
	}

	/** The observed tests that `choice` runs, each once, in the order the baseline ran them. Its patterns are whole classes and names, so they are looked up (as in `restrict`). **/
	public static function testsOf(choice:Choice, selected:Selected):Array<String> {
		var patterns = [for (p in choice.patterns) p => true];
		var found = new Map<String, Bool>();
		var tests:Array<String> = [];
		for (t in selected.observed.tests) {
			var c = classOf(t.name);
			var runs = if (choice.all) selected.picked == null || (selected.picked.exists(c) && selected.picked.get(c).indexOf(t.name) >= 0) else patterns.exists(t.name) || patterns.exists(c + ".*");
			if (runs && !found.exists(t.name)) {
				found.set(t.name, true);
				tests.push(t.name);
			}
		}
		return tests;
	}

	/** The choice that runs these observed tests and no others (`Doubts`), with the classes theirs depend on: one that has none of `tests` runs whole. **/
	public static function only(tests:Array<String>, selected:Selected):Choice {
		var names = [for (t in tests) t => true];
		var classes:Array<String> = [];
		for (t in tests)
			if (classes.indexOf(classOf(t)) < 0)
				classes.push(classOf(t));
		var whole = dependencies(classes, selected.observed);
		var seconds = 0.0;
		for (t in selected.observed.tests)
			if (names.exists(t.name) || whole.indexOf(classOf(t.name)) >= 0)
				seconds += t.seconds;
		return {all: false, ignored: false, patterns: tests.copy(), seconds: seconds, reachedBy: []};
	}

	static function compare(a:String, b:String):Int
		return a < b ? -1 : a > b ? 1 : 0;

	/** The number of mutants reached only outside tests. **/
	public static function outsideOnly(choices:Map<String, Choice>):Int {
		var n = 0;
		for (c in choices)
			if (c.all)
				n++;
		return n;
	}

	/** `hxmutate: 29 mutants are reached only outside tests: each runs every test` **/
	public static function outsideLine(n:Int, ignoreStatic:Bool):String {
		var these = n == 1 ? "1 mutant is" : '$n mutants are';
		return 'hxmutate: $these reached only outside tests: ' + (ignoreStatic ? (n == 1 ? "it is" : "they are") + " ignored (ignoreStatic)" : (n == 1 ? "it runs" : "each runs") + " every test");
	}

	/**
		The most seconds a run of `choice` may take: `(time to start + the times of its tests) × timeoutFactor + timeoutMS`.
		The time to start is what the baseline took besides its tests; a run of every test is the baseline's time
		(`Mutants.timeout`). With more than one worker `scale` is how much slower the tests are under load (`Load`).
	**/
	public static function timeout(choice:Choice, reach:Observed, cfg:Settings, scale = 1.0):Float {
		var start = 0.0;
		if (!choice.all) {
			var tests = 0.0;
			for (t in reach.tests)
				tests += t.seconds;
			start = Math.max(0, reach.baselineSeconds - tests);
		}
		return (start + choice.seconds) * scale * cfg.timeoutFactor + cfg.timeoutMS / 1000;
	}

	// --- files: the baseline's have no number; each worker has its own (`worker` from 1)

	static function testsFile(plan:PlanData, ?worker:Int):String
		return plan.workDir + (worker == null ? "/tests.txt" : '/tests-$worker.txt');

	static function resultsFile(plan:PlanData, ?worker:Int):String
		return plan.workDir + (worker == null ? "/results.txt" : '/results-$worker.txt');

	/** Before the baseline: the runtime writes what it learns about the tests (`Env.RESULTS`). **/
	public static function beforeBaseline(plan:PlanData, ?tests:Array<String>):Void {
		removeFile(resultsFile(plan));
		filter = tests == null ? [] : tests;
		if (filter.length > 0)
			File.saveContent(filterFile(plan), filter.join("\n") + "\n");
		Sys.putEnv(Env.TESTS, filterValue(plan));
		Sys.putEnv(Env.RESULTS, resultsFile(plan));
	}

	/** The `tests` patterns of this run: only these tests take part, in every run. **/
	static var filter:Array<String> = [];

	/** With several builds, each has its own `tests` patterns: makes these the ones of the runs that follow (`beforeBaseline` wrote their file). **/
	public static function useTests(tests:Array<String>):Void {
		filter = tests == null ? [] : tests;
	}

	/** The file of the `tests` patterns, written once and only read after. **/
	static function filterFile(plan:PlanData):String
		return plan.workDir + "/filter.txt";

	/** `Env.TESTS` for a run of every test: the `tests` patterns' file, or empty (every test) when there are none. **/
	static function filterValue(plan:PlanData):String
		return filter.length == 0 ? "" : filterFile(plan);

	/** The observed tests that the `tests` patterns pick, by class, in the order they ran; null when there are no patterns. **/
	public static function pickedBy(reach:Observed, tests:Array<String>):Null<Map<String, Array<String>>> {
		if (tests.length == 0)
			return null;
		var pick = new TestPick(tests);
		var byClass = new Map<String, Array<String>>();
		for (t in reach.tests)
			if (pick.has(t.name)) {
				var c = classOf(t.name);
				if (!byClass.exists(c))
					byClass.set(c, []);
				byClass.get(c).push(t.name);
			}
		return byClass;
	}

	/**
		Each choice's tests, as the names of the observed tests that `tests` also picks (`picked`): the baseline ran only
		those. A choice's patterns are whole classes and names (`choose`), so they are looked up and not matched: there may be ten thousand choices and thousands of tests.
	**/
	static function restrict(choices:Iterable<Choice>, reach:Observed, picked:Null<Map<String, Array<String>>>):Void {
		if (picked == null)
			return;
		for (c in choices) {
			if (c.all)
				continue;
			var names = new Map<String, Bool>();
			for (p in c.patterns) {
				var whole = p.endsWith(".*");
				var of = picked.get(whole ? p.substr(0, p.length - 2) : classOf(p));
				if (of != null)
					for (n in of)
						if (whole || n == p)
							names.set(n, true);
			}
			c.patterns = [for (t in reach.tests) if (names.exists(t.name)) t.name];
		}
	}

	/** The classes' dependencies the baseline's run wrote, and no more. **/
	public static function afterBaseline(plan:PlanData):Map<String, Array<String>> {
		var depends = new Map<String, Array<String>>();
		for (line in resultLines(plan)) {
			var f = line.split("\t");
			if (f[0] == "depends" && f.length > 2)
				depends.set(f[1], f.slice(2));
		}
		Sys.putEnv(Env.RESULTS, "");
		Sys.putEnv(Env.TESTS, "");
		return depends;
	}

	/** The tests the last run on `worker` finished (the baseline's with none), as `{name, passed}`. **/
	public static function ran(plan:PlanData, ?worker:Int):Array<{name:String, passed:Bool}> {
		var tests = [];
		for (line in resultLines(plan, worker)) {
			var f = line.split("\t");
			if (f[0] == "test" && f.length > 2)
				tests.push({name: f[1], passed: f[2] == "pass"});
		}
		return tests;
	}

	/** How long each test may take in a mutant's run, from the seconds the baseline's results give it; null when they give none. A test that ran twice has its longest time. **/
	public static function eachTest(plan:PlanData, cfg:Settings):Null<TestLimits> {
		var seconds = new Map<String, Float>();
		var any = false;
		for (line in resultLines(plan)) {
			var f = line.split("\t");
			var s = f[0] == "test" && f.length > 3 ? Std.parseFloat(f[3]) : Math.NaN;
			if (Math.isNaN(s))
				continue;
			any = true;
			if (!seconds.exists(f[1]) || seconds.get(f[1]) < s)
				seconds.set(f[1], s);
		}
		return any ? {seconds: seconds, factor: cfg.timeoutFactor, plus: cfg.timeoutMS / 1000} : null;
	}

	/** The test the baseline's run began last, or null when none did or the framework tells no names. **/
	public static function lastStarted(plan:PlanData):Null<String> {
		var name = null;
		for (line in resultLines(plan)) {
			var f = line.split("	");
			if (f[0] == "start" && f.length > 1)
				name = f[1];
		}
		return name;
	}

	/** The test the last run on `worker` (the baseline's with none) began and never finished, as when the program ended in it, or null. **/
	public static function stoppedIn(plan:PlanData, ?worker:Int):Null<String> {
		var name = null;
		for (line in resultLines(plan, worker)) {
			var f = line.split("\t");
			if (f[0] == "start" && f.length > 1)
				name = f[1];
			else if (f[0] == "test" && f.length > 1 && f[1] == name)
				name = null;
		}
		return name;
	}

	/** Whether the last run on `worker` started a test. **/
	public static function started(plan:PlanData, worker:Int):Bool {
		return Lambda.exists(resultLines(plan, worker), l -> l.startsWith("start\t"));
	}

	/** Takes the results of the last run on `worker` away. **/
	public static function forget(plan:PlanData, worker:Int):Void
		removeFile(resultsFile(plan, worker));

	static function resultLines(plan:PlanData, ?worker:Int):Array<String> {
		var path = resultsFile(plan, worker);
		if (!FileSystem.exists(path))
			return [];
		return [for (l in File.getContent(path).split("\n")) if (l.trim() != "") l.trim()];
	}

	static function removeFile(path:String):Void {
		hxmutate.Files.delete(path);
	}

	/**
		The run of mutant `id` on `worker`. Stopped at `limit` seconds, it is by default (`Retry`) run once more
		at three times that, and the second run decides. With `Accept` it stays a `Timeout`: the check alone
		decides (`Mutants.run` with more than one worker). With `Long` there is one run, at three times the limit
		(`Load.checkAlone`). With a choice that selects tests, the run executes those only, and one that ran no
		test is no verdict: the mutant is run again with every test, at `fullLimit`, treated the same way. With
		`begun`, a run that ended in the middle of its first test did run one (`Load.confirm`). Each
		worker has its own files, so runs on two workers never share one. A run is stopped as at its limit when one of its
		tests runs longer than its own (`time.md`, "A time limit for each test"): `scale` is the allowance for load in it, the one `limit` has.
	**/
	public static function test(plan:PlanData, id:String, worker:Int, choice:Null<Choice>, limit:Float, fullLimit:Float, scale:Float, on:OnStop = Retry, begun = false):ExecResult {
		var every = choice == null || choice.all;
		var run = confirmed(plan, id, worker, every ? null : choice, every ? fullLimit : limit, scale, on);
		if (!every && !run.timedOut && ran(plan, worker).length == 0 && !(begun && stoppedIn(plan, worker) != null))
			run = confirmed(plan, id, worker, null, fullLimit, scale, on);
		if (!run.timedOut && plan.quickest != null && !started(plan, worker))
			Program.starts(plan, worker, fullLimit);
		return run;
	}

	/**
		One run of every test, or of `choice`'s, with no mutant on `worker`, for the rounds under load (`Load`): it stops
		at no failing test, and writes each test's result to the worker's file.
	**/
	public static function unmutated(plan:PlanData, worker:Int, limit:Float, ?choice:Choice):ExecResult {
		return once(plan, Env.NO_MUTANT, worker, choice, limit);
	}

	static function confirmed(plan:PlanData, id:String, worker:Int, choice:Null<Choice>, limit:Float, scale:Float, on:OnStop):ExecResult {
		function tried(times:Int):ExecResult
			return once(plan, id, worker, choice, limit * times, plan.eachTest == null ? null : TestClock.scaled(plan.eachTest, scale, times));
		if (on == Long)
			return tried(3);
		var run = tried(1);
		if (run.timedOut && on == Retry)
			run = tried(3);
		return run;
	}

	/** One run, stopped at `limit` or when a test runs longer than `each` gives it. **/
	static function once(plan:PlanData, id:String, worker:Int, choice:Null<Choice>, limit:Float, ?each:TestLimits):ExecResult {
		removeFile(resultsFile(plan, worker));
		// With no choice every test runs, and still writes its result: the test that killed a mutant is named (`killedBy`).
		var tests = filterValue(plan);
		if (choice != null) {
			tests = testsFile(plan, worker);
			File.saveContent(tests, choice.patterns.join("\n") + "\n");
		}
		var run = Plan.runTests(plan, limit, [
			Env.ACTIVE => id,
			Env.WORKER => "" + worker,
			Env.TESTS => tests,
			Env.RESULTS => resultsFile(plan, worker),
			Env.COVERAGE => ""
		], each == null ? null : new TestClock(resultsFile(plan, worker), each));
		Program.check(plan);
		return run;
	}
}
