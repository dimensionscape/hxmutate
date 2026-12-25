package hxmutate.runner;

import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.Selected;

/**
	The per-test parts of the report with `perTest` (`coverage.md`, "Tests in the report"): each
	mutant's `coveredBy`, the report's `testFiles`, and a Killed mutant's `killedBy`. Which tests reach
	a mutant is `Selection`'s; this module writes it into the report.
**/
class TestFiles {
	/** Sets `coveredBy` on each result: the tests that reach its mutant, sorted; none for a mutant no test reaches. **/
	public static function coveredBy(results:Array<MutantResult>, selected:Selected):Void {
		for (r in results) {
			var c = selected.choices.get(r.id);
			r.coveredBy = c == null ? [] : c.reachedBy.copy();
		}
	}

	/** The report's `testFiles`: each test the baseline ran, under the file of its class. **/
	public static function build(selected:Selected):Dynamic {
		return buildAll([{build: null, selected: selected}]);
	}

	/**
		The `testFiles` of several builds (`builds.md`): a test is under the file of its class, and its name starts with
		its build's name and a colon, so two builds' tests of one class are listed under one file.
	**/
	public static function buildAll(sets:Array<{build:Null<String>, selected:Selected}>):Dynamic {
		var names:Array<String> = [];
		var files:Array<String> = [];
		var fileOfName = new Map<String, String>();
		var byFile = new Map<String, Array<String>>();
		for (set in sets)
			for (t in set.selected.observed.tests) {
				var n = Builds.named(set.build, t.name);
				if (names.indexOf(n) < 0) {
					names.push(n);
					fileOfName.set(n, fileOf(t.name));
				}
			}
		names.sort(compare);
		for (n in names) {
			var f = fileOfName.get(n);
			if (!byFile.exists(f)) {
				byFile.set(f, []);
				files.push(f);
			}
			byFile.get(f).push(n);
		}
		files.sort(compare);
		var out:Dynamic = {};
		for (f in files)
			Reflect.setField(out, f, {tests: [for (n in byFile.get(f)) {id: n, name: n}]});
		return out;
	}

	/** The file of a test's class: `math.Vector2Test.testAdd` is `math/Vector2Test.hx`. **/
	public static function fileOf(test:String):String {
		return Selection.classOf(test).split(".").join("/") + ".hx";
	}

	/**
		A Killed mutant's `killedBy`: the first test that failed in its last run, whose tests are `ran`. With none,
		the run exited without a failing test and the `statusReason` gives the exit status; `endedIn` is the test it
		ended in the middle of, if any. What an earlier run said is gone.
	**/
	public static function killed(r:MutantResult, ran:Array<{name:String, passed:Bool}>, endedIn:Null<String>, code:Null<Int>):Void {
		clear(r);
		for (t in ran)
			if (!t.passed) {
				r.killedBy = [t.name];
				return;
			}
		r.statusReason = 'exit status $code, no test failed';
		r.endedIn = endedIn;
	}

	/** Takes away what an earlier run said about a kill. **/
	public static function clear(r:MutantResult):Void {
		r.killedBy = null;
		r.statusReason = null;
		r.endedIn = null;
	}

	static function compare(a:String, b:String):Int
		return a < b ? -1 : a > b ? 1 : 0;
}
