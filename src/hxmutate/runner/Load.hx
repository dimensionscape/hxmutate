package hxmutate.runner;

import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Exec.ExecResult;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.Choice;
import hxmutate.runner.Selection.OnStop;
import hxmutate.runner.Selection.Selected;

/** What the run learns about the tests under load, and what the mutants' runs need of it. **/
typedef Loaded = {
	/** The workers to use: the ones asked for, or fewer when the tests failed with that many at once. **/
	workers:Int,
	/** Whether runs share the machine (more than one worker): then load may have changed a verdict. **/
	shared:Bool,
	/** The seconds that set the timeouts: the slowest run of the load round, else the baseline's. **/
	seconds:Float,
	/** `seconds` over the baseline's: what a selected run's baseline time is scaled by. **/
	scale:Float,
	/**
		The tests that failed under load although the baseline passed (`perTest` only): the round's, and with any of
		those, the ones whose kill didn't happen again (`Load.doubt`). Workers share it: with several, hold their lock.
	**/
	unreliable:Array<String>,
	/** The ids of the mutants whose run failed with no failing test, such as an exit after the last one, and didn't fail again (`Load.confirm`). **/
	unconfirmed:Map<String, Bool>,
	/** The timeout of a run with the machine to itself: the baseline's. **/
	aloneTimeout:Float
}

/**
	Tests under load, and verdicts checked alone (`workers.md`). Before any mutant runs, with more than
	one worker, the unmutated tests run on every worker at once: `round`. When that names a test, each
	`Killed` is run again at once: `confirm`. After all the other runs, so do the classes of the tests that
	killed, with no mutant and on every worker at once: `classRounds`. Then a verdict that load could have
	caused is run again, a few at a time: `checkAlone`.
**/
class Load {
	/**
		The load round. `runs` is the number of mutants to run: no more workers than that are used. A run
		that fails although the baseline passed: with `perTest` the tests that failed, the one the program ended
		in too, are named as unreliable and the run goes on; else the workers are halved and the round is made again, down to 1.
	**/
	public static function round(plan:PlanData, cfg:Settings, runs:Int, workers:Int, baselineSeconds:Float, perTest:Bool, print:String->Void):Loaded {
		var loaded:Loaded = {
			workers: workers,
			shared: false,
			seconds: baselineSeconds,
			scale: 1.0,
			unreliable: [],
			unconfirmed: new Map(),
			aloneTimeout: Mutants.timeout(baselineSeconds, cfg)
		};
		var at = Std.int(Math.min(workers, runs));
		while (at > 1) {
			var results = together(plan, at, cfg.dryRunTimeoutMinutes * 60);
			var slowest = 0.0;
			for (r in results)
				slowest = Math.max(slowest, r.seconds);
			var failed = Lambda.exists(results, r -> r.code != 0 || r.timedOut);
			var unreliable = failures(plan, results);
			if (!failed || (perTest && unreliable.length > 0)) {
				if (unreliable.length > 0)
					print(unreliableLine(unreliable));
				loaded.shared = true;
				loaded.seconds = slowest;
				loaded.scale = slowest / baselineSeconds;
				loaded.unreliable = unreliable;
				return loaded;
			}
			var half = Std.int(at / 2);
			print('hxmutate: the tests fail when $at run at once: using $half worker' + (half == 1 ? "" : "s"));
			at = half;
			loaded.workers = half;
		}
		return loaded;
	}

	/** The tests that failed in the copies `together` ran, sorted: the one a program ended in the middle of too, but not the one a run stopped at its limit was in. **/
	public static function failures(plan:PlanData, results:Array<ExecResult>):Array<String> {
		var names:Array<String> = [];
		for (w in 0...results.length) {
			var r = results[w];
			if (r.code == 0 && !r.timedOut)
				continue;
			var failed = [for (t in Selection.ran(plan, w + 1)) if (!t.passed) t.name];
			var endedIn = r.timedOut ? null : Selection.stoppedIn(plan, w + 1);
			if (endedIn != null)
				failed.push(endedIn);
			for (n in failed)
				if (names.indexOf(n) < 0)
					names.push(n);
		}
		names.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return names;
	}

	/** `hxmutate: 1 test is unreliable under load: system.TimerTest.testDelay` **/
	public static function unreliableLine(names:Array<String>):String {
		var n = names.length;
		return 'hxmutate: ' + (n == 1 ? "1 test is" : '$n tests are') + ' unreliable under load: ' + names.join(", ");
	}

	/** `hxmutate: 1 more test is unreliable under load: media.FadeTest.testFadeOut` **/
	public static function moreLine(name:String):String {
		return 'hxmutate: 1 more test is unreliable under load: $name';
	}

	/** The unmutated tests, or those of `choice`, on `n` workers at once, worker `w` being `HXMUTATE_WORKER` `w`; the results by worker. **/
	static function together(plan:PlanData, n:Int, limit:Float, ?choice:Choice):Array<ExecResult> {
		var results:Array<ExecResult> = [for (_ in 0...n) null];
		// A sweep at one run's timeout would stop the others too: it is made once, at the end.
		Exec.sweepOnTimeout = false;
		try {
			Pool.run(n, n, (job, _) -> results[job] = Selection.unmutated(plan, job + 1, limit, choice));
		} catch (e:Dynamic) {
			Exec.sweepOnTimeout = true;
			throw e;
		}
		Exec.sweepOnTimeout = true;
		Tree.sweep(Exec.sweepDirs);
		return results;
	}

	/** The test that failed in the run of `r`, a `Killed`: the one the program ended in the middle of is one too. Null when none did. **/
	public static function failing(r:MutantResult):Null<String> {
		return r.killedBy == null ? r.endedIn : r.killedBy[0];
	}

	/** Whether load could have caused `r`'s verdict: a `Timeout`, or a `Killed` whose failing test is unreliable under load or, with no failing test, that didn't happen again. **/
	public static function suspect(load:Loaded, r:MutantResult):Bool {
		if (r.status == "Timeout")
			return true;
		var test = failing(r);
		return r.status == "Killed" && (test == null ? load.unconfirmed.exists(r.id) : load.unreliable.indexOf(test) >= 0);
	}

	/**
		Runs the mutant of `r`, a `Killed`, again at once on `worker` (`workers.md`, "Kills confirmed"): against the class of
		the test that failed, or with no failing test, against `choice`, the tests of the first run. Whether it failed
		again; `r` then is that run's. A run stopped at its limit is no failing test. `fullLimit` is the limit of a run of every test.
	**/
	public static function confirm(plan:PlanData, r:MutantResult, worker:Int, choice:Null<Choice>, fullLimit:Float, selected:Selected, load:Loaded):Bool {
		var test = failing(r);
		var again = test == null ? choice : Selection.classOnly(test, selected);
		var limit = again == null ? fullLimit : Selection.timeout(again, selected.observed, selected.cfg, load.scale);
		var run = Selection.test(plan, r.id, worker, again, limit, fullLimit, Accept, true);
		if (run.timedOut || run.code == 0)
			return false;
		var ran = Selection.ran(plan, worker), endedIn = Selection.stoppedIn(plan, worker);
		if (test != null && endedIn == null && !Lambda.exists(ran, t -> !t.passed))
			return false;
		r.duration = run.seconds * 1000;
		TestFiles.killed(r, ran, endedIn, run.code);
		return true;
	}

	/** `r`, a `Killed`, didn't happen again: the test that failed is unreliable under load too, and `r` is `suspect`. Call it with the workers' lock held. **/
	public static function doubt(load:Loaded, r:MutantResult, print:String->Void):Void {
		var test = failing(r);
		if (test == null)
			load.unconfirmed.set(r.id, true);
		else if (load.unreliable.indexOf(test) < 0) {
			load.unreliable.push(test);
			print(moreLine(test));
		}
	}

	/**
		After every run under load and before any check alone: copies of a test that share a file fail together, so the
		run that confirmed a kill may have failed for the reason the first one did (`workers.md`, "Kills confirmed"). `jobs`
		(indices into `results`) are the mutants whose kills were confirmed: the class of each test that killed one runs once,
		with no mutant, on every worker at once. A test that fails there is unreliable under load too, so its kills are `suspect`.
		A run has three times the limit of a confirming run: one that is stopped all the same says nothing.
	**/
	public static function classRounds(plan:PlanData, results:Array<MutantResult>, jobs:Array<Int>, selected:Selected, load:Loaded, print:String->Void):Void {
		// With one worker the copies would be one: it says nothing about load.
		if (load.workers < 2)
			return;
		var tests = new Map<String, String>();
		for (i in jobs) {
			var test = failing(results[i]);
			if (results[i].status == "Killed" && test != null && !suspect(load, results[i]))
				tests.set(Selection.classOf(test), test);
		}
		var classes = [for (c in tests.keys()) c];
		classes.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		for (c in classes) {
			var choice = Selection.classOnly(tests.get(c), selected);
			var limit = 3 * Selection.timeout(choice, selected.observed, selected.cfg, load.scale);
			for (test in failures(plan, together(plan, load.workers, limit, choice)))
				if (load.unreliable.indexOf(test) < 0) {
					load.unreliable.push(test);
					print(moreLine(test));
				}
		}
	}

	/** How many verdicts are checked alone at once (`time.md`): a quarter of the workers, and at least one. **/
	public static function aloneAtOnce(workers:Int):Int {
		return Std.int(Math.max(1, Std.int(workers / 4)));
	}

	/**
		Runs again, after every other run, each of `jobs` (indices into `built.mutants`) whose verdict load
		could have caused, a few at a time (`aloneAtOnce`). The status of that run replaces the first. It is
		one run, with three times the limit (`time.md`, "One long try for a timeout"). One that fails, whichever
		test failed, is run once more after those, with nothing else running, and that run's status is the one kept. The lines are printed in the order of `jobs`, whatever the order the runs end in, those of
		the last runs after the others.
	**/
	public static function checkAlone(plan:PlanData, built:Built, results:Array<MutantResult>, jobs:Array<Int>, selected:Null<Selected>, load:Loaded, saved:Null<Saved>, print:String->Void):Void {
		var again = [for (i in jobs) if (suspect(load, results[i])) i];
		if (again.length == 0)
			return;
		print('hxmutate: ${again.length} result' + (again.length == 1 ? "" : "s") + ' to check again, alone');
		var atOnce = aloneAtOnce(load.workers);
		var was = [for (i in again) results[i].status];
		// One run of a job, whose result replaces the last one.
		function test(job:Int, worker:Int):MutantResult {
			var m = built.mutants[again[job]], r = results[again[job]];
			var choice = selected == null ? null : selected.choices.get(m.id);
			var limit = choice == null ? load.aloneTimeout : Selection.timeout(choice, selected.observed, selected.cfg);
			var run = Selection.test(plan, m.id, worker, choice, limit, load.aloneTimeout, Long);
			r.duration = run.seconds * 1000;
			r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
			r.killedBy = null;
			r.statusReason = null;
			r.endedIn = null;
			if (r.status == "Killed" && selected != null)
				TestFiles.killed(r, Selection.ran(plan, worker), Selection.stoppedIn(plan, worker), run.code);
			return r;
		}
		// The job is decided: it is saved, and this is its line.
		function decided(job:Int, r:MutantResult):String {
			if (saved != null)
				saved.add(r);
			return 'hxmutate: alone: ${r.status} (was ${was[job]}) ${r.mutatorName} ${r.file}:${r.location.start.line} ${r.replacement}';
		}
		var lock = new sys.thread.Mutex();
		// A line is empty for a job that is left to the last runs.
		var lines:Array<Null<String>> = [for (_ in again) null];
		var printed = 0;
		var last:Array<Int> = [];
		// A sweep at one run's timeout would stop the other runs too: it is made once, at the end.
		if (atOnce > 1)
			Exec.sweepOnTimeout = false;
		try {
			Pool.run(again.length, atOnce, (job, worker) -> {
				var r = test(job, worker);
				lock.acquire();
				if (r.status == "Killed") {
					last.push(job);
					lines[job] = "";
				} else
					lines[job] = decided(job, r);
				while (printed < lines.length && lines[printed] != null) {
					if (lines[printed] != "")
						print(lines[printed]);
					printed++;
				}
				lock.release();
			});
		} catch (e:Dynamic) {
			Exec.sweepOnTimeout = true;
			throw e;
		}
		if (atOnce > 1) {
			Exec.sweepOnTimeout = true;
			Tree.sweep(Exec.sweepDirs);
		}
		// Nothing else runs now (`workers.md`, "Verdicts checked alone").
		last.sort((a, b) -> a - b);
		for (job in last)
			print(decided(job, test(job, 1)));
	}
}
