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
			throw new Failure('the tests fail with no mutant active (${why(plan, baseline.code)}); they must pass before mutation testing.\n'
				+ tail(baseline.stdout + "\n" + baseline.stderr));
		return baseline.seconds;
	}

	/**
		What the error for failing tests says in its brackets (`hxmutate.md`, Baseline): the exit status and, with a test
		framework hxmutate knows, the tests that failed (the first `NAMED`, and how many in all), the test the program
		stopped in, or that no test failed.
	**/
	static function why(plan:PlanData, code:Int):String {
		var text = 'exit status $code';
		if (!FileSystem.exists(plan.workDir + "/" + hxmutate.UtestHook.FRAMEWORK))
			return text;
		var failed = [for (t in Selection.ran(plan)) if (!t.passed) t.name];
		var stopped = Selection.stoppedIn(plan);
		if (failed.length > 0) {
			var names = failed.slice(0, NAMED).join(", ");
			var more = failed.length - NAMED;
			text += ', ${failed.length} ' + (failed.length == 1 ? "test" : "tests") + ' failed: $names' + (more > 0 ? ' and $more more' : "");
		}
		if (stopped != null)
			text += (failed.length > 0 ? ", then stopped in " : ", stopped in ") + stopped;
		else if (failed.length == 0)
			text += ", no test failed";
		return text;
	}

	/** How many failed tests the error names. **/
	static inline var NAMED = 10;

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
