package hxmutate.runner;

import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Exec.ExecResult;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.OnStop;
import hxmutate.runner.Selection.Selected;

/** What the run learns about the tests under load, and what the mutants' runs need of it. **/
typedef Loaded = {
	/** The workers to use: the ones asked for, or fewer when the tests failed with that many at once. **/
	workers:Int,
	/** Whether runs share the machine (more than one worker): then load may have changed a verdict. **/
	shared:Bool,
	/** The seconds that set the timeouts: the slowest run of the load round, else the baseline's. **/
	seconds:Float,
	/** `seconds` over the baseline's: what a selected run's baseline time is scaled by. **/
	scale:Float,
	/** The tests that failed under load although the baseline passed (`perTest` only). **/
	unreliable:Array<String>,
	/** The timeout of a run with the machine to itself: the baseline's. **/
	aloneTimeout:Float
}

/**
	Tests under load, and verdicts checked alone (`workers.md`). Before any mutant runs, with more than
	one worker, the unmutated tests run on every worker at once: `round`. After the other runs, a
	verdict that load could have caused is run again, a few at a time, after the other runs: `checkAlone`.
**/
class Load {
	/**
		The load round. `runs` is the number of mutants to run: no more workers than that are used. A run
		that fails although the baseline passed: with `perTest` the tests that failed are named as
		unreliable and the run goes on; else the workers are halved and the round is made again, down to 1.
	**/
	public static function round(plan:PlanData, cfg:Settings, runs:Int, workers:Int, baselineSeconds:Float, perTest:Bool, print:String->Void):Loaded {
		var loaded:Loaded = {
			workers: workers,
			shared: false,
			seconds: baselineSeconds,
			scale: 1.0,
			unreliable: [],
			aloneTimeout: Mutants.timeout(baselineSeconds, cfg)
		};
		var at = Std.int(Math.min(workers, runs));
		while (at > 1) {
			var results = together(plan, at, cfg.dryRunTimeoutMinutes * 60);
			var slowest = 0.0;
			var unreliable:Array<String> = [];
			var failed = false;
			for (w in 0...results.length) {
				var r = results[w];
				slowest = Math.max(slowest, r.seconds);
				if (r.code == 0 && !r.timedOut)
					continue;
				failed = true;
				for (t in Selection.ran(plan, w + 1))
					if (!t.passed && unreliable.indexOf(t.name) < 0)
						unreliable.push(t.name);
			}
			if (!failed || (perTest && unreliable.length > 0)) {
				unreliable.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
				if (unreliable.length > 0)
					print(unreliableLine(unreliable));
				loaded.shared = true;
				loaded.seconds = slowest;
				loaded.scale = slowest / baselineSeconds;
				loaded.unreliable = unreliable;
				return loaded;
			}
			var half = Std.int(at / 2);
			print('hxmutate: the tests fail when $at run at once: using $half worker' + (half == 1 ? "" : "s"));
			at = half;
			loaded.workers = half;
		}
		return loaded;
	}

	/** `hxmutate: 1 test is unreliable under load: system.TimerTest.testDelay` **/
	public static function unreliableLine(names:Array<String>):String {
		var n = names.length;
		return 'hxmutate: ' + (n == 1 ? "1 test is" : '$n tests are') + ' unreliable under load: ' + names.join(", ");
	}

	/** The unmutated tests on `n` workers at once, worker `w` being `HXMUTATE_WORKER` `w`; the results by worker. **/
	static function together(plan:PlanData, n:Int, limit:Float):Array<ExecResult> {
		var results:Array<ExecResult> = [for (_ in 0...n) null];
		// A sweep at one run's timeout would stop the others too: it is made once, at the end.
		Exec.sweepOnTimeout = false;
		try {
			Pool.run(n, n, (job, _) -> results[job] = Selection.unmutated(plan, job + 1, limit));
		} catch (e:Dynamic) {
			Exec.sweepOnTimeout = true;
			throw e;
		}
		Exec.sweepOnTimeout = true;
		Tree.sweep(Exec.sweepDirs);
		return results;
	}

	/** Whether load could have caused `r`'s verdict: a `Timeout`, or a `Killed` whose failing test is unreliable under load. **/
	public static function suspect(load:Loaded, r:MutantResult):Bool {
		if (r.status == "Timeout")
			return true;
		return r.status == "Killed" && r.killedBy != null && load.unreliable.indexOf(r.killedBy[0]) >= 0;
	}

	/** How many verdicts are checked alone at once (`time.md`): a quarter of the workers, and at least one. **/
	public static function aloneAtOnce(workers:Int):Int {
		return Std.int(Math.max(1, Std.int(workers / 4)));
	}

	/**
		Runs again, after every other run, each of `jobs` (indices into `built.mutants`) whose verdict load
		could have caused, a few at a time (`aloneAtOnce`). The status of that run replaces the first. It is
		one run, with three times the limit (`time.md`, "One long try for a timeout"). The lines
		are printed in the order of `jobs`, whatever the order the runs end in.
	**/
	public static function checkAlone(plan:PlanData, built:Built, results:Array<MutantResult>, jobs:Array<Int>, selected:Null<Selected>, load:Loaded, saved:Null<Saved>, print:String->Void):Void {
		var again = [for (i in jobs) if (suspect(load, results[i])) i];
		if (again.length == 0)
			return;
		print('hxmutate: ${again.length} result' + (again.length == 1 ? "" : "s") + ' to check again, alone');
		var atOnce = aloneAtOnce(load.workers);
		var lock = new sys.thread.Mutex();
		var lines:Array<Null<String>> = [for (_ in again) null];
		var printed = 0;
		// A sweep at one run's timeout would stop the other runs too: it is made once, at the end.
		if (atOnce > 1)
			Exec.sweepOnTimeout = false;
		try {
			Pool.run(again.length, atOnce, (job, worker) -> {
				var i = again[job];
				var m = built.mutants[i], r = results[i];
				var was = r.status;
				var choice = selected == null ? null : selected.choices.get(m.id);
				var limit = choice == null ? load.aloneTimeout : Selection.timeout(choice, selected.observed, selected.cfg);
				var run = Selection.test(plan, m.id, worker, choice, limit, load.aloneTimeout, Long);
				lock.acquire();
				r.duration = run.seconds * 1000;
				r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
				r.killedBy = null;
				r.statusReason = null;
				if (r.status == "Killed" && selected != null)
					TestFiles.killed(r, Selection.ran(plan, worker), run.code);
				if (saved != null)
					saved.add(r);
				lines[job] = 'hxmutate: alone: ${r.status} (was $was) ${m.mutatorName} ${m.file}:${m.location.start.line} ${m.replacement}';
				while (printed < lines.length && lines[printed] != null)
					print(lines[printed++]);
				lock.release();
			});
		} catch (e:Dynamic) {
			Exec.sweepOnTimeout = true;
			throw e;
		}
		if (atOnce > 1) {
			Exec.sweepOnTimeout = true;
			Tree.sweep(Exec.sweepDirs);
		}
	}
}
