package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.runner.Plan.PlanData;

using StringTools;

/**
	The baseline: the tests run once with no mutant active, and must pass. The time they take is
	what the timeout of each mutant is worked out from. Item D3 adds the limit on how long they may take.
**/
class Baseline {
	/** The seconds the baseline took. **/
	public static function run(plan:PlanData):Float {
		var baseline = Exec.run(plan.test.program, plan.test.args);
		if (baseline.code != 0)
			throw new Failure('the tests fail with no mutant active; they must pass before mutation testing.\n' + tail(baseline.stdout + "\n" + baseline.stderr));
		return baseline.seconds;
	}

	static function tail(text:String, lines = 30):String {
		var all = text.trim().split("\n");
		return all.slice(Std.int(Math.max(0, all.length - lines))).join("\n");
	}
}
