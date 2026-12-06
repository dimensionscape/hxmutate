package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.rt.Env;
import sys.FileSystem;
import hxmutate.runner.Plan.PlanData;

using StringTools;

/**
	The baseline: the tests run once with no mutant active, and must pass. The time they take is
	what the timeout of each mutant is worked out from, and they may take no longer than
	`dryRunTimeoutMinutes` (in `hxmutate.json`).
**/
class Baseline {
	/**
		The seconds the baseline took. With `coverage`, the run records what the tests reach into
		that file (see `rt/Coverage.hx`); it is the only run that does.
	**/
	public static function run(plan:PlanData, dryRunTimeoutMinutes:Float, ?coverage:String):Float {
		if (coverage != null && FileSystem.exists(coverage))
			FileSystem.deleteFile(coverage);
		Sys.putEnv(Env.COVERAGE, coverage == null ? "" : coverage);
		// The baseline is on worker 1 (`workers.md`, "Telling workers apart").
		Sys.putEnv(Env.WORKER, "1");
		var baseline = Plan.runTests(plan, dryRunTimeoutMinutes * 60);
		Sys.putEnv(Env.COVERAGE, "");
		Sys.putEnv(Env.WORKER, "");
		if (baseline.timedOut) {
			var unit = dryRunTimeoutMinutes == 1 ? "minute" : "minutes";
			throw new Failure('the tests ran for more than ${dryRunTimeoutMinutes} $unit with no mutant active (dryRunTimeoutMinutes)');
		}
		if (baseline.code != 0)
			throw new Failure('the tests fail with no mutant active; they must pass before mutation testing.\n' + tail(baseline.stdout + "\n" + baseline.stderr));
		return baseline.seconds;
	}

	static function tail(text:String, lines = 30):String {
		var all = text.trim().split("\n");
		return all.slice(Std.int(Math.max(0, all.length - lines))).join("\n");
	}
}
