package hxmutate.runner;

import hxmutate.runner.Load.Loaded;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.Choice;
import hxmutate.runner.Selection.Selected;
import sys.thread.Mutex;

/** A test set aside: load may be why it failed or ran out of time. **/
typedef Aside = {
	test:String,
	timedOut:Bool
}

/** What is still to be checked alone about one mutant. **/
typedef Doubt = {
	/** The tests set aside, in the order they are checked; null when no test can be named, and every test of the mutant runs again. **/
	asides:Null<Array<Aside>>,
	/** The mutant's tests that haven't run: they follow when those set aside pass. **/
	left:Array<String>,
	/** Whether another test kills the mutant, whatever those set aside do. The result has that kill's `killedBy`. **/
	killed:Bool,
	/** The seconds of the runs that passed so far. **/
	seconds:Float
}

/**
	The tests that load puts in doubt, with `perTest` and more than one worker (`time.md`, "Only the doubtful tests run
	again"). `run` is a mutant's turn among the others: a test that ran out of time, or that failed and is unreliable
	under load, is set aside, and the mutant's other tests go on. `check` is what comes at the end, alone: the tests set
	aside, and no others. One for each build's run; the workers share it.

	A test is never counted as failed because an earlier one of its class was left out: before a part of a class
	decides anything, that part runs once with no mutant (`passes`).
**/
class Doubts {
	/** After this many timeouts a mutant's run stops: it most likely never ends. **/
	static inline var MOST_TIMEOUTS = 3;

	final plan:PlanData;
	final selected:Selected;
	final load:Loaded;
	/** The limit of a run of every test under load. **/
	final fullLimit:Float;
	/** The workers' lock: held for `load`, `print` and what follows here. **/
	final lock:Mutex;
	final print:String->Void;

	/** By mutant id. **/
	final doubts = new Map<String, Doubt>();
	/** The tests that passed before a confirmed kill, by mutant id: they don't run again should the kill not stand (`reopen`). **/
	final passed = new Map<String, Array<String>>();
	/** Whether some tests of a class pass with no mutant and without the others, by their names (`passes`). **/
	final parts = new Map<String, Bool>();
	/** Each observed name, once: the results files give a new string every time. **/
	final names:Map<String, String>;

	public function new(plan:PlanData, selected:Selected, load:Loaded, fullLimit:Float, lock:Mutex, print:String->Void) {
		this.plan = plan;
		this.selected = selected;
		this.load = load;
		this.fullLimit = fullLimit;
		this.lock = lock;
		this.print = print;
		names = [for (t in selected.observed.tests) t.name => t.name];
	}

	/** Whether the mutant `id` is to be checked alone. Call it with the lock held, or once the workers are done. **/
	public function has(id:String):Bool
		return doubts.exists(id);

	/**
		Runs the mutant of `r` on `worker`, among the other workers' runs, and gives `r` its status: the one to stand, or with
		something in doubt (`has`) the one that is checked alone. Returns the test that killed it twice, when kills are
		confirmed (`workers.md`, "Kills confirmed"): its class is still to run again under load.
	**/
	public function run(r:MutantResult, worker:Int):Null<String> {
		var choice = selected.choices.get(r.id);
		var next = choice, tests:Null<Array<String>> = null;
		var asides:Array<Aside> = [], done = new Map<String, Bool>();
		var seconds = 0.0, timeouts = 0;
		while (true) {
			var limit = Selection.timeout(next, selected.observed, selected.cfg, load.scale);
			var run = Selection.test(plan, r.id, worker, next, limit, fullLimit, load.scale, Accept, next != choice);
			r.duration = run.seconds * 1000;
			seconds += run.seconds;
			TestFiles.clear(r);
			r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
			if (r.status == "Survived") {
				settle(r, {asides: asides, left: [], killed: false, seconds: seconds});
				return null;
			}
			var ran = Selection.ran(plan, worker), test = Selection.stoppedIn(plan, worker);
			for (t in ran)
				if (t.passed)
					done.set(t.name, true);
			if (r.status == "Killed") {
				TestFiles.killed(r, ran, test, run.code);
				test = Load.failing(r);
			}
			// A class that depends on another brings it whole, with what was set aside there.
			var back = test != null && isAside(asides, test);
			if (r.status == "Killed" && !back) {
				var kill = confirmed(r, worker, next, asides);
				test = Load.failing(r);
				// With tests left out, an exit that no test explains may be their doing.
				if (kill.stands && (test == null ? asides.length == 0 : fits(test, kill.choice, asides, worker))) {
					var by = kill.twice ? test : null;
					if (by != null) {
						var before = [for (n in done.keys()) if (names.exists(n)) names.get(n)];
						lock.acquire();
						passed.set(r.id, before);
						lock.release();
					}
					settle(r, {asides: asides, left: [], killed: true, seconds: seconds});
					return by;
				}
			}
			if (test == null || back) {
				settle(r, {asides: null, left: [], killed: false, seconds: 0});
				return null;
			}
			asides.push({test: test, timedOut: r.status == "Timeout"});
			if (tests == null)
				tests = Selection.testsOf(choice, selected);
			var left = rest(tests, done, asides);
			if (r.status == "Timeout" && ++timeouts == MOST_TIMEOUTS) {
				// The first of the timeouts is the first to be checked.
				var first = Lambda.find(asides, a -> a.timedOut);
				asides.remove(first);
				asides.unshift(first);
				settle(r, {asides: asides, left: left, killed: false, seconds: 0});
				return null;
			}
			if (left.length == 0) {
				settle(r, {asides: asides, left: [], killed: false, seconds: 0});
				return null;
			}
			next = Selection.only(left, selected);
		}
	}

	/**
		Whether `r`, a `Killed` of a run of `choice`, stands, whether it happened twice, and the choice of the run it is from
		now. One that doesn't happen again makes its test unreliable under load (`Load.doubt`).
	**/
	function confirmed(r:MutantResult, worker:Int, choice:Choice, asides:Array<Aside>):{stands:Bool, twice:Bool, choice:Choice} {
		lock.acquire();
		var doubtful = Load.suspect(load, r), ask = load.unreliable.length > 0 && !doubtful;
		lock.release();
		if (!ask)
			return {stands: !doubtful, twice: false, choice: choice};
		var test = Load.failing(r), again = choice;
		if (test != null) {
			again = Selection.classOnly(test, selected);
			if (asides.length > 0) {
				var all = Selection.testsOf(again, selected);
				var others = [for (t in all) if (!isAside(asides, t)) t];
				if (others.length < all.length)
					again = Selection.only(others, selected);
			}
		}
		var twice = Load.confirm(plan, r, worker, again, fullLimit, selected, load);
		lock.acquire();
		if (!twice)
			Load.doubt(load, r, print);
		// The second run may have failed in another test, or another worker has named this one.
		var stands = !Load.suspect(load, r);
		lock.release();
		return {stands: stands, twice: twice, choice: twice ? again : choice};
	}

	/** Whether the failure of `test` in a run of `choice` is the mutant's doing although `asides` were left out: with no mutant, the tests of its class pass without them. **/
	function fits(test:String, choice:Choice, asides:Array<Aside>, worker:Int):Bool {
		var of = Selection.classOf(test);
		if (!Lambda.exists(asides, a -> Selection.classOf(a.test) == of))
			return true;
		return passes([for (t in Selection.testsOf(choice, selected)) if (Selection.classOf(t) == of) t], worker, false);
	}

	/** The observed tests of the class of `test`. **/
	function ofClass(test:String):Array<String> {
		var of = Selection.classOf(test);
		return [for (t in Selection.testsOf(Selection.classOnly(test, selected), selected)) if (Selection.classOf(t) == of) t];
	}

	/**
		Whether `tests`, of one class, pass with no mutant when the others of their class don't run. Each part is tried once;
		one that failed among the other runs is tried again when it is to run `alone`, as load may be why.
	**/
	function passes(tests:Array<String>, worker:Int, alone:Bool):Bool {
		var name = tests.join("\n"), key = alone ? "alone\n" + name : name;
		lock.acquire();
		var good = parts.get(name) == true, known = parts.get(key);
		lock.release();
		if (good || known != null)
			return good || known;
		var choice = Selection.only(tests, selected);
		var run = Selection.unmutated(plan, worker, 3 * Selection.timeout(choice, selected.observed, selected.cfg, load.scale), choice);
		good = !run.timedOut && run.code == 0;
		lock.acquire();
		parts.set(key, good);
		lock.release();
		return good;
	}

	/** Something is in doubt when a test was set aside, less those that failed when another test kills the mutant anyway. **/
	function settle(r:MutantResult, d:Doubt):Void {
		if (d.asides != null) {
			if (d.killed)
				d.asides = d.asides.filter(a -> a.timedOut);
			if (d.asides.length == 0)
				return;
			r.status = Lambda.exists(d.asides, a -> a.timedOut) ? "Timeout" : "Killed";
		}
		lock.acquire();
		doubts.set(r.id, d);
		lock.release();
	}

	/**
		After the classes of the confirmed kills ran again (`Load.classRounds`): when the test that killed the mutant of `r` is
		unreliable under load after all, it is set aside too, and the tests that hadn't run when it failed follow it.
	**/
	public function reopen(r:MutantResult):Void {
		var test = Load.failing(r);
		if (test == null || load.unreliable.indexOf(test) < 0)
			return;
		var before = passed.get(r.id), d = doubts.get(r.id);
		var asides = d == null ? [] : d.asides;
		asides.push({test: test, timedOut: false});
		var done = [for (t in (before == null ? [] : before)) t => true];
		TestFiles.clear(r);
		settle(r, {asides: asides, left: rest(Selection.testsOf(selected.choices.get(r.id), selected), done, asides), killed: false, seconds: 0});
	}

	/**
		Checks the mutant of `r` alone: each test set aside on its own, then the tests that haven't run. Returns whether `r`
		is decided. A failure isn't, except in the `last` runs, with nothing else running: called again, this goes on from the test that failed.
	**/
	public function check(r:MutantResult, worker:Int, last:Bool):Bool {
		var d = doubts.get(r.id);
		while (d.asides == null || d.asides.length > 0 || d.left.length > 0) {
			var every = d.asides == null;
			var next = every ? selected.choices.get(r.id) : whole(d.asides.length > 0 ? [d.asides[0].test] : d.left, worker);
			var limit = Selection.timeout(next, selected.observed, selected.cfg);
			var run = Selection.test(plan, r.id, worker, next, limit, load.aloneTimeout, 1.0, Long, !every);
			if (run.timedOut) {
				TestFiles.clear(r);
				r.status = "Timeout";
				r.duration = run.seconds * 1000;
				return true;
			}
			if (run.code != 0 && !d.killed) {
				r.status = "Killed";
				r.duration = run.seconds * 1000;
				TestFiles.killed(r, Selection.ran(plan, worker), Selection.stoppedIn(plan, worker), run.code);
				return last;
			}
			d.seconds += run.seconds;
			if (every)
				d.asides = [];
			else if (d.asides.length > 0)
				d.asides.shift();
			else
				d.left = [];
		}
		r.status = d.killed ? "Killed" : "Survived";
		if (!d.killed) {
			TestFiles.clear(r);
			r.duration = d.seconds * 1000;
		}
		return true;
	}

	/** The choice that runs `tests` alone. A class some of whose tests aren't there, and which doesn't pass so with no mutant, runs whole. **/
	function whole(tests:Array<String>, worker:Int):Choice {
		var classes = new Map<String, Array<String>>(), order:Array<String> = [];
		for (t in tests) {
			var c = Selection.classOf(t);
			if (!classes.exists(c)) {
				classes.set(c, []);
				order.push(c);
			}
			classes.get(c).push(t);
		}
		var all:Array<String> = [];
		for (c in order) {
			var some = classes.get(c), every = ofClass(some[0]);
			all = all.concat(some.length >= every.length || passes(some, worker, true) ? some : every);
		}
		return Selection.only(all, selected);
	}

	/**
		The tests of a mutant that are still to run: of `tests`, the classes with a test that hasn't passed (`done`) and isn't set
		aside, less the ones set aside. Such a class runs from its first test on, as a later one may need an earlier one.
	**/
	static function rest(tests:Array<String>, done:Map<String, Bool>, asides:Array<Aside>):Array<String> {
		var open = new Map<String, Bool>();
		for (t in tests)
			if (!done.exists(t) && !isAside(asides, t))
				open.set(Selection.classOf(t), true);
		return [for (t in tests) if (open.exists(Selection.classOf(t)) && !isAside(asides, t)) t];
	}

	static function isAside(asides:Array<Aside>, test:String):Bool
		return Lambda.exists(asides, a -> a.test == test);
}
