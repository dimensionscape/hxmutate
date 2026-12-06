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
		var names:Array<String> = [];
		for (t in selected.observed.tests)
			if (names.indexOf(t.name) < 0)
				names.push(t.name);
		names.sort(compare);
		var byFile = new Map<String, Array<String>>();
		var files:Array<String> = [];
		for (n in names) {
			var f = fileOf(n);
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
		A Killed mutant's `killedBy`: the first test that failed in its last run. With none, the run
		exited without a failing test and the `statusReason` gives the exit status.
	**/
	public static function killed(r:MutantResult, ran:Array<{name:String, passed:Bool}>, code:Null<Int>):Void {
		for (t in ran)
			if (!t.passed) {
				r.killedBy = [t.name];
				return;
			}
		r.statusReason = 'exit status $code, no test failed';
	}

	static function compare(a:String, b:String):Int
		return a < b ? -1 : a > b ? 1 : 0;
}
