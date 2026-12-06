package hxmutate.runner;

import hxmutate.rt.Env;
import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.Selected;

/**
	Runs the tests once for each mutant, in the manifest's order, and gives each an outcome:
	`CompileError` for one that was left out, `NoCoverage` for one `reached` doesn't name (not run), else `Killed`, `Survived` or `Timeout`. A run stopped at the
	limit is run once more at three times the limit: `Timeout` only if that is stopped too. Prints a line as
	each finishes. A mutant that was left out has no place in the run; the others are counted from 1.
**/
class Mutants {
	/** How long one test run may take: the baseline's time times `timeoutFactor`, plus `timeoutMS`. **/
	public static function timeout(baselineSeconds:Float, cfg:Settings):Float {
		return baselineSeconds * cfg.timeoutFactor + cfg.timeoutMS / 1000;
	}

	/** The runs that will be made: the mutants that weren't left out and, with `reached` (ids), were reached. **/
	public static function toRun(built:Built, ?reached:Map<String, Bool>):Int {
		var n = 0;
		for (m in built.mutants)
			if (!m.excluded && isReached(m.id, reached))
				n++;
		return n;
	}

	/** The runs that will be made: `toRun`, less the mutants that `ignore` or `ignoreStatic` leave out. **/
	public static function runs(built:Built, ?reached:Map<String, Bool>, ?selected:Selected, ?ignores:Map<String, String>):Int {
		var n = 0;
		for (m in built.mutants)
			if (!m.excluded && isReached(m.id, reached) && !(ignores != null && ignores.exists(m.id))
				&& !(selected != null && selected.choices.exists(m.id) && selected.choices.get(m.id).ignored))
				n++;
		return n;
	}

	/** No coverage analysis (`reached` is null): every mutant counts as reached. **/
	static function isReached(id:String, reached:Null<Map<String, Bool>>):Bool {
		return reached == null || reached.exists(id);
	}

	/** `hxmutate: 3219 mutants to run, about 4 h 50 min` **/
	public static function announce(runs:Int, baselineSeconds:Float):String {
		var minutes = Math.round(runs * baselineSeconds / 60);
		var about = if (runs * baselineSeconds < 60) Std.int(Math.max(1, Math.round(runs * baselineSeconds))) + " s" else if (minutes < 60) minutes + " min" else Std.int(minutes / 60) + " h " + (minutes % 60) + " min";
		return 'hxmutate: $runs mutant' + (runs == 1 ? "" : "s") + ' to run, about $about';
	}

	public static function run(plan:PlanData, built:Built, timeout:Float, print:String->Void, ?reached:Map<String, Bool>, ?selected:Selected, ?ignores:Map<String, String>):Array<MutantResult> {
		var results:Array<MutantResult> = [];
		var n = runs(built, reached, selected, ignores);
		var done = 0;
		Watchdog.progress(0, built.mutants.length);
		for (m in built.mutants) {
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
			} else if (ignores != null && ignores.exists(m.id)) {
				r.status = "Ignored";
				r.statusReason = ignores.get(m.id);
			} else if (!isReached(m.id, reached)) {
				r.status = "NoCoverage";
			} else if (selected != null && selected.choices.exists(m.id) && selected.choices.get(m.id).ignored) {
				r.status = "Ignored";
				r.statusReason = "reached only outside tests (ignoreStatic)";
			} else {
				Sys.putEnv(Env.ACTIVE, m.id);
				// A run stopped at the limit is confirmed by one more run (thread 60fec781e6c4), and a selected run that ran no test is run again with every test: `Selection.test`.
				var choice = selected == null ? null : selected.choices.get(m.id);
				var limit = choice == null ? timeout : Selection.timeout(choice, selected.observed, selected.cfg);
				var run = Selection.test(plan, choice, limit, timeout);
				r.duration = run.seconds * 1000;
				done++;
				r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
				if (r.status == "Killed" && selected != null)
					TestFiles.killed(r, Selection.ran(plan), run.code);
			}
			results.push(r);
			Watchdog.progress(results.length, built.mutants.length);
			print((m.excluded || r.status == "NoCoverage" || r.status == "Ignored" ? "" : '[$done/$n] ') + '${r.status} ${m.mutatorName} ${m.file}:${m.location.start.line} ${m.replacement}');
		}
		Sys.putEnv(Env.ACTIVE, "");
		return results;
	}
}
