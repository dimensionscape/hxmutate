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
		if (coverage != null)
			hxmutate.Files.delete(coverage);
		Sys.putEnv(Env.COVERAGE, coverage == null ? "" : coverage);
		// The baseline is on worker 1 (`workers.md`, "Telling workers apart").
		Sys.putEnv(Env.WORKER, "1");
		var baseline = Plan.runTests(plan, dryRunTimeoutMinutes * 60);
		Sys.putEnv(Env.COVERAGE, "");
		Sys.putEnv(Env.WORKER, "");
		if (baseline.timedOut) {
			var last = Selection.lastStarted(plan);
			var unit = dryRunTimeoutMinutes == 1 ? "minute" : "minutes";
			throw new Failure('the tests ran for more than ${dryRunTimeoutMinutes} $unit with no mutant active (dryRunTimeoutMinutes)' + (last == null ? "" : '; the last test to start was $last'));
		}
		if (baseline.code != 0)
			throw new Failure('the tests fail with no mutant active; they must pass before mutation testing.\n' + tail(baseline.stdout + "\n" + baseline.stderr));
		return baseline.seconds;
	}

	/** The line printed when the baseline passed but a test framework hxmutate knows reported no test (`projects.md`). **/
	public static inline var NO_TEST = "hxmutate: warning: the tests passed with no mutant active, but no test ran: check that the test program starts its tests";

	/**
		Warns, and the run goes on, when the baseline passed and the framework reported no test, and
		says so by returning true: no test reached any mutant (`Runner`). Only with a framework hxmutate
		knows: a program judged by its exit status alone has none.
	**/
	public static function warnIfNoTest(plan:PlanData, print:String->Void):Bool {
		if (FileSystem.exists(plan.workDir + "/" + hxmutate.UtestHook.FRAMEWORK) && Selection.ran(plan).length == 0) {
			print(NO_TEST);
			return true;
		}
		return false;
	}

	static function tail(text:String, lines = 30):String {
		var all = text.trim().split("\n");
		return all.slice(Std.int(Math.max(0, all.length - lines))).join("\n");
	}
}
