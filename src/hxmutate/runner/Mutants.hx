package hxmutate.runner;

import hxmutate.runner.Build.Built;
import hxmutate.runner.Load.Loaded;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.OnStop.Accept;
import hxmutate.runner.Selection.OnStop.Retry;
import hxmutate.runner.Selection.Selected;

/**
	Runs the tests once for each mutant, in the manifest's order, and gives each an outcome:
	`CompileError` for one that was left out, `NoCoverage` for one `reached` doesn't name (not run), else `Killed`, `Survived` or `Timeout`. A run stopped at the
	limit is run once more at three times the limit: `Timeout` only if that is stopped too. Prints a line as
	each finishes. With several workers, a `Killed` is confirmed by a second run when some test fails under load, the classes of the tests that killed run once more at the end, and then a `Timeout`, a `Killed` by a test that fails under load and one that isn't confirmed are run again alone (`Load`). A mutant that was left out has no place in the run; the others are counted from 1.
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

	/** Whether the run of mutant `m` is to be made: it wasn't left out, and the baseline reached it (when it says). **/
	public static function runnable(m:hxmutate.Manifest.ManifestEntry, ?reached:Map<String, Bool>, ?selected:Selected, ?ignores:Map<String, String>):Bool {
		return !m.excluded && isReached(m.id, reached) && !(ignores != null && ignores.exists(m.id))
			&& !(selected != null && selected.choices.exists(m.id) && selected.choices.get(m.id).ignored);
	}

	/** No coverage analysis (`reached` is null): every mutant counts as reached. **/
	static function isReached(id:String, reached:Null<Map<String, Bool>>):Bool {
		return reached == null || reached.exists(id);
	}

	/**
		`hxmutate: 3219 mutants to run`. With `mutants`, the number of different mutants, and more runs than that (several builds), it says both: `5 mutants to run, up to 10 runs`. The time comes later, from the pace of the runs themselves (`Estimate`).
	**/
	public static function announce(runs:Int, mutants = -1):String {
		var count = mutants < 0 || mutants == runs ? '$runs mutant' + (runs == 1 ? "" : "s") + ' to run' : '$mutants mutant' + (mutants == 1 ? "" : "s") + ' to run, up to $runs runs';
		return 'hxmutate: $count';
	}

	/** A time as `18 s`, `4 min` or `4 h 50 min`. **/
	public static function about(seconds:Float):String {
		var minutes = Math.round(seconds / 60);
		return if (seconds < 60) Std.int(Math.max(1, Math.round(seconds))) + " s" else if (minutes < 60) minutes + " min" else Std.int(minutes / 60) + " h " + (minutes % 60) + " min";
	}

	/**
		`workers` mutants are tested at once (`workers.md`, "Workers"). The results, and the lines printed,
		are in the manifest's order whatever the number of workers: a line is printed once every
		mutant before it has its result.
	**/
	public static function run(plan:PlanData, built:Built, timeout:Float, print:String->Void, ?reached:Map<String, Bool>, ?selected:Selected, ?ignores:Map<String, String>, workers = 1, ?saved:Saved, ?load:Loaded, ?reuse:Map<String, Dynamic>, ?estimate:Estimate):Array<MutantResult> {
		var n = runs(built, reached, selected, ignores);
		// The runs `reuse` makes unnecessary: their lines are printed with no count (`Incremental`).
		var reused = [for (_ in built.mutants) false];
		var total = built.mutants.length;
		var results:Array<MutantResult> = [];
		var jobs:Array<Int> = [];
		// The kills confirmed under load, by this run and the stopped one it continues: the classes that killed them run again before they stand.
		var confirmed:Array<Int> = [];
		for (i in 0...total) {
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
			} else if (ignores != null && ignores.exists(m.id)) {
				r.status = "Ignored";
				r.statusReason = ignores.get(m.id);
			} else if (!isReached(m.id, reached)) {
				r.status = "NoCoverage";
			} else if (selected != null && selected.choices.exists(m.id) && selected.choices.get(m.id).ignored) {
				r.status = "Ignored";
				r.statusReason = "reached only outside tests (ignoreStatic)";
			} else if (saved != null && saved.has(m.id)) {
				saved.apply(r);
				if (saved.isConfirmed(m.id))
					confirmed.push(i);
			} else if (reuse != null && reuse.exists(m.id)) {
				Incremental.apply(r, reuse.get(m.id));
				reused[i] = true;
				n--;
			} else {
				jobs.push(i);
			}
			results.push(r);
		}

		// Lines go out in order: `printed` is how many have been, `done` how many of those were runs.
		var lock = new sys.thread.Mutex();
		var finished = [for (r in results) r.status != ""];
		var printed = 0, done = 0, have = total - jobs.length;
		function flush() {
			while (printed < total && finished[printed]) {
				var m = built.mutants[printed], r = results[printed];
				var ran = !(m.excluded || r.status == "NoCoverage" || r.status == "Ignored" || reused[printed]);
				if (ran)
					done++;
				print((ran ? '[$done/$n] ' : "") + '${r.status} ${m.mutatorName} ${m.file}:${m.location.start.line} ${Runner.spaced(m.replacement)}');
				printed++;
			}
		}
		Watchdog.progress(have, total);
		flush();

		// A sweep at one run's timeout would stop the other workers' runs too: it is made once, at the end.
		var shared = workers > 1 && jobs.length > 1;
		// A result load could have caused is saved once it is checked alone, so a stopped run does it again.
		var alone = shared && load != null && load.shared;
		if (shared)
			Exec.sweepOnTimeout = false;
		try {
			Pool.run(jobs.length, workers, (job, worker) -> {
				var i = jobs[job];
				var m = built.mutants[i], r = results[i];
				// A run stopped at the limit is confirmed by one more run (thread 60fec781e6c4), and a selected run that ran no test is run again with every test: `Selection.test`.
				var choice = selected == null ? null : selected.choices.get(m.id);
				var scale = load == null ? 1.0 : load.scale;
				var limit = choice == null ? timeout : Selection.timeout(choice, selected.observed, selected.cfg, scale);
				// With a check alone at the end, a run stopped at the limit is a `Timeout` that the check decides (`time.md`, "One long try for a timeout").
				var run = Selection.test(plan, m.id, worker, choice, limit, timeout, scale, alone ? Accept : Retry);
				r.duration = run.seconds * 1000;
				r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
				if (r.status == "Killed" && selected != null)
					TestFiles.killed(r, Selection.ran(plan, worker), Selection.stoppedIn(plan, worker), run.code);
				// Once the load round has named a test, a kill is confirmed (`workers.md`, "Kills confirmed"). One by a test already known to be unreliable is left to the check alone, which decides it whatever a run under load says.
				var again = false, doubtful = false;
				if (alone && selected != null && r.status == "Killed") {
					lock.acquire();
					again = load.unreliable.length > 0 && !Load.suspect(load, r);
					lock.release();
					doubtful = again && !Load.confirm(plan, r, worker, choice, timeout, selected, load);
				}
				lock.acquire();
				if (doubtful)
					Load.doubt(load, r, print);
				var stands = !(alone && Load.suspect(load, r));
				// A kill with no failing test has no class to run again.
				var by = again && stands ? Load.failing(r) : null;
				if (by != null)
					confirmed.push(i);
				if (saved != null && stands)
					saved.add(r, by);
				finished[i] = true;
				have++;
				Watchdog.progress(have, total);
				flush();
				if (estimate != null)
					estimate.ran(print);
				lock.release();
			});
		} catch (e:Dynamic) {
			Exec.sweepOnTimeout = true;
			throw e;
		}
		if (shared) {
			Exec.sweepOnTimeout = true;
			Tree.sweep(Exec.sweepDirs);
		}
		if (confirmed.length > 0 && selected != null && load != null)
			Load.classRounds(plan, results, confirmed, selected, load, print);
		// What load could have changed is run again, alone, after all the others (`workers.md`, "Verdicts checked alone"): of the saved results, only the confirmed kills.
		if (load != null) {
			var check = [for (_ in results) false];
			for (i in (alone ? jobs.concat(confirmed) : confirmed))
				check[i] = true;
			Load.checkAlone(plan, built, results, [for (i in 0...total) if (check[i]) i], selected, load, saved, print);
		}
		return results;
	}
}

/**
	The time left, printed once, after twice as many runs as there are workers have finished: the runs still to make, at the pace of the ones made, with the workers running at once (`hxmutate.md`, "Progress"). A run with fewer runs than that gets none. Several builds share one, so the pace and the count are of the whole run.
**/
class Estimate {
	public var total(default, null):Int;
	public var done(default, null) = 0;

	var after:Int;
	var started:Float;
	var said = false;
	var now:Void->Float;

	/** `total` runs to make by `workers` at once; `now` is the clock in seconds. **/
	public function new(total:Int, workers:Int, ?now:Void->Float) {
		this.total = total;
		this.now = now == null ? haxe.Timer.stamp : now;
		after = 2 * Std.int(Math.max(1, workers));
		started = this.now();
	}

	/** A run has finished: says the time left when it is the one. Call it with the lock held. **/
	public function ran(print:String->Void):Void {
		done++;
		if (said || done < after || done >= total)
			return;
		said = true;
		var elapsed = now() - started;
		print('hxmutate: about ' + Mutants.about((total - done) * elapsed / done) + ' left, not counting timeouts');
	}
}
