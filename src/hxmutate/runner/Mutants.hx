package hxmutate.runner;

import hxmutate.rt.Env;
import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;

/**
	Runs the tests once for each mutant, in the manifest's order, and gives each an outcome:
	`CompileError` for one that was left out, else `Killed`, `Survived` or `Timeout`. Prints a line as
	each finishes. Item A1 adds the "mutants to run" line before the first.
**/
class Mutants {
	/** How long one test run may take: the baseline's time times `timeoutFactor`, plus `timeoutMS`. **/
	public static function timeout(baselineSeconds:Float, cfg:Settings):Float {
		return baselineSeconds * cfg.timeoutFactor + cfg.timeoutMS / 1000;
	}

	public static function run(plan:PlanData, built:Built, timeout:Float, print:String->Void):Array<MutantResult> {
		var results:Array<MutantResult> = [];
		var n = built.mutants.length;
		for (i in 0...n) {
			var m = built.mutants[i];
			var r:MutantResult = {
				id: m.id,
				file: m.file,
				mutatorName: m.mutatorName,
				replacement: m.replacement,
				location: m.location,
				status: ""
			};
			if (m.excluded) {
				r.status = "CompileError";
				var reason = built.reasons.get(m.key);
				if (reason != null)
					r.statusReason = reason;
			} else {
				Sys.putEnv(Env.ACTIVE, m.id);
				var run = Exec.run(plan.test.program, plan.test.args, timeout);
				r.duration = run.seconds * 1000;
				r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
			}
			results.push(r);
			print('[${i + 1}/$n] ${r.status} ${m.mutatorName} ${m.file}:${m.location.start.line} ${m.replacement}');
		}
		Sys.putEnv(Env.ACTIVE, "");
		return results;
	}
}
