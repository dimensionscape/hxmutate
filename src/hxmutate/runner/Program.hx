package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.Reads;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Selection.Choice;
import hxmutate.runner.Selection.Observed;

using StringTools;

/**
	Whether the test program is still the one hxmutate built, and still starts its tests. A run of anything else
	says nothing about a mutant, so each of these stops hxmutate with an error, and the results before it are kept.

	- The build's output file is looked at after each test run (`hxmutate.md`, "A test program that changes during the
	  run"): building the tests without hxmutate writes to the same place.
	- When no test started in a mutant's run, one test runs with no mutant (`coverage.md`, "A run that tests nothing").
**/
class Program {
	/** The build is done: its output is the program every run is to have. **/
	public static function made(plan:PlanData):Void {
		var now = plan.output == null ? null : Reads.stamp(plan.output);
		plan.made = now == null || now.s < 0 ? null : now;
	}

	/** After the baseline: a program that run changed is written by the hxml's own `--cmd` lines, and isn't checked. **/
	public static function afterBaseline(plan:PlanData):Void {
		if (plan.made != null && !same(plan))
			plan.made = null;
	}

	/** After a test run: throws when the program isn't the one hxmutate built. **/
	public static function check(plan:PlanData):Void {
		if (plan.made == null || same(plan))
			return;
		var file = plan.output.startsWith(plan.dir + "/") ? plan.output.substr(plan.dir.length + 1) : plan.output;
		if (Reads.stamp(plan.output).s < 0)
			throw new Failure('$file is gone: something deleted it during the run. Run again to continue.');
		throw new Failure('$file changed during the run, so it no longer has the mutants. Don\'t build the tests while hxmutate runs. Run again to continue.');
	}

	static function same(plan:PlanData):Bool {
		var now = Reads.stamp(plan.output);
		return now.s == plan.made.s && now.m == plan.made.m;
	}

	/** The baseline's quickest test, as the tests of a run; null when it ran none. **/
	public static function quickest(reach:Observed):Null<Choice> {
		var best = null;
		for (t in reach.tests)
			if (best == null || t.seconds < best.seconds)
				best = t;
		return best == null ? null : {all: false, ignored: false, patterns: [best.name], seconds: best.seconds, reachedBy: []};
	}

	/**
		No test started in the run of a mutant on `worker`: runs the quickest test with no mutant, once more if that one doesn't
		start, and throws when it still doesn't. When it does, it was the mutant, and the worker's results are empty again, as its run left them.
	**/
	public static function starts(plan:PlanData, worker:Int, limit:Float):Void {
		var status = "";
		for (_ in 0...2) {
			var run = Selection.unmutated(plan, worker, limit, plan.quickest);
			var started = Selection.started(plan, worker);
			Selection.forget(plan, worker);
			if (started)
				return;
			status = run.timedOut ? "stopped at the time limit" : 'exit status ${run.code}';
		}
		throw new Failure('the tests no longer start, even with no mutant active ($status)');
	}
}
