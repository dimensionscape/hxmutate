package workers;

import hxmutate.runner.Config;
import hxmutate.runner.Load;
import hxmutate.runner.Load.Loaded;
import hxmutate.runner.Mutants;
import hxmutate.runner.Mutants.Estimate;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Runner;
import hxmutate.runner.Selection;
import hxmutate.runner.Selection.Choice;
import hxmutate.runner.Selection.Observed;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/** Tests under load, and verdicts checked alone (`workers.md`). **/
class TestLoad extends FixtureTest {
	function testTheUnreliableLine() {
		Assert.equals("hxmutate: 1 test is unreliable under load: system.TimerTest.testDelay", Load.unreliableLine(["system.TimerTest.testDelay"]));
		Assert.equals("hxmutate: 2 tests are unreliable under load: A.a, B.b", Load.unreliableLine(["A.a", "B.b"]));
	}

	/** time.md: a quarter of the workers, and at least one. **/
	function testVerdictsAreCheckedAloneAFewAtATime() {
		Assert.equals(1, Load.aloneAtOnce(1));
		Assert.equals(1, Load.aloneAtOnce(3));
		Assert.equals(1, Load.aloneAtOnce(4));
		Assert.equals(2, Load.aloneAtOnce(8));
		Assert.equals(4, Load.aloneAtOnce(16));
		Assert.equals(5, Load.aloneAtOnce(23));
	}

	/** hxmutate.md, "Progress": the line after the baseline has the count and no time. **/
	function testTheFirstLineHasNoTime() {
		Assert.equals("hxmutate: 1053 mutants to run", Mutants.announce(1053));
		Assert.equals("hxmutate: 1 mutant to run", Mutants.announce(1));
		// Several builds: 5 mutants run in 2 builds are 5 mutants, and up to 10 runs (the run's summary says 5 mutants).
		Assert.equals("hxmutate: 5 mutants to run, up to 10 runs", Mutants.announce(10, 5));
		Assert.equals("hxmutate: 1 mutant to run, up to 2 runs", Mutants.announce(2, 1));
		Assert.equals("hxmutate: 5 mutants to run", Mutants.announce(5, 5));
	}

	function testTimesAreWrittenInSecondsMinutesAndHours() {
		Assert.equals("1 s", Mutants.about(0.2));
		Assert.equals("18 s", Mutants.about(18));
		Assert.equals("4 min", Mutants.about(240));
		Assert.equals("4 h 50 min", Mutants.about(4 * 3600 + 50 * 60));
	}

	/** time.md: the estimate says what it doesn't count; it comes once, after twice as many runs as workers. **/
	function testTheEstimateComesOnceAfterTwiceTheWorkers() {
		var clock = 0.0, said:Array<String> = [];
		var e = new Estimate(100, 4, () -> clock);
		for (i in 0...7) {
			clock += 2;
			e.ran(said.push);
		}
		Assert.same([], said);
		// 8 runs in 16 s: 92 more at 2 s each.
		clock += 2;
		e.ran(said.push);
		Assert.same(["hxmutate: about 3 min left, not counting timeouts"], said);
		for (i in 0...20) {
			clock += 2;
			e.ran(said.push);
		}
		Assert.equals(1, said.length);
	}

	function testAShortRunGetsNoEstimate() {
		var said:Array<String> = [];
		var e = new Estimate(7, 4, () -> 0.0);
		for (i in 0...7)
			e.ran(said.push);
		Assert.same([], said);
		// Nothing is left to wait for when the last run is the 8th.
		var e = new Estimate(8, 4, () -> 0.0);
		for (i in 0...8)
			e.ran(said.push);
		Assert.same([], said);
	}

	function testWhatLoadCouldHaveCaused() {
		var load:Loaded = {
			workers: 4,
			shared: true,
			seconds: 1,
			scale: 1,
			unreliable: ["A.a"],
			unconfirmed: new Map(),
			aloneTimeout: 1
		};
		function result(status:String, ?by:String):MutantResult {
			var r:MutantResult = {
				id: "x",
				file: "f.hx",
				mutatorName: "M",
				replacement: "r",
				location: {start: {line: 1, column: 1}, end: {line: 1, column: 2}},
				status: status
			};
			if (by != null)
				r.killedBy = [by];
			return r;
		}
		Assert.isTrue(Load.suspect(load, result("Timeout")));
		Assert.isTrue(Load.suspect(load, result("Killed", "A.a")));
		Assert.isFalse(Load.suspect(load, result("Killed", "B.b")));
		Assert.isFalse(Load.suspect(load, result("Survived")));
	}

	function testTheLimitOfASelectedRunScalesWithLoad() {
		var cfg = Config.parse('{"hxml": "test.hxml", "timeoutFactor": 2, "timeoutMS": 1000}');
		var choice:Choice = {all: true, ignored: false, patterns: [], seconds: 3, reachedBy: []};
		var observed:Observed = {tests: [], outside: [], depends: new Map(), baselineSeconds: 3};
		Assert.floatEquals(7, Selection.timeout(choice, observed, cfg));
		Assert.floatEquals(13, Selection.timeout(choice, observed, cfg, 2));
	}

	/** A test that fails only when two runs overlap is named, the run goes on with every worker, and its kills are run again alone. **/
	function testATestThatFailsUnderLoadIsNamedAndItsKillsAreCheckedAlone() {
		Assert.equals(0, runWith("workers/lock", 1));
		var alone = statusesOf("workers/lock");
		Assert.isTrue(alone.length >= 5, alone.join(", "));
		assertNoLoadLines();
		Assert.equals(0, runWith("workers/lock", 4));
		Assert.contains("hxmutate: 1 test is unreliable under load: LockTest.testOneAtATime", out);
		Assert.equals(0, linesWith("run at once").length, "no halving");
		Assert.isTrue(linesWith("hxmutate: alone: ").length >= 1, "a kill by that test was run again: " + out.join("\n"));
		Assert.same(alone, statusesOf("workers/lock"));
	}

	/** A run that is stopped at its limit only because the machine is busy ends `Survived`, as it does alone. **/
	function testASlowRunIsCheckedAloneAndSurvives() {
		Assert.equals(0, runWith("workers/slow", 1));
		var alone = statusesOf("workers/slow");
		Assert.isTrue(alone.length >= 2, alone.join(", "));
		assertNoLoadLines();
		Assert.equals(0, runWith("workers/slow", 4));
		Assert.isTrue(linesWith("(was Timeout)").length >= 1, "a run that timed out was run again: " + out.join("\n"));
		for (l in linesWith("hxmutate: alone: "))
			Assert.stringContains("alone: Survived (was Timeout)", l);
		Assert.same(alone, statusesOf("workers/slow"));
		Assert.equals(-1, statusesOf("workers/slow").join(" ").indexOf("Timeout"));
	}

	/** With 8 workers two verdicts are checked at once (time.md): the same statuses. **/
	function testTwoAtOnceGiveTheSameStatuses() {
		Assert.equals(0, runWith("workers/slow", 1));
		var alone = statusesOf("workers/slow");
		Assert.equals(0, runWith("workers/slow", 8));
		Assert.isTrue(linesWith("(was Timeout)").length >= 1, out.join("\n"));
		Assert.same(alone, statusesOf("workers/slow"));
	}

	/** time.md, "One long try for a timeout": the runs each mutant got, from the files the fixture's test leaves. **/
	function runsOf(fixture:String):Array<Int> {
		var dir = "fixtures/" + fixture + "/out";
		var counts = new Map<String, Int>();
		for (f in FileSystem.readDirectory(dir))
			if (f.startsWith("ran-")) {
				var id = f.substring(4, f.lastIndexOf("-"));
				counts.set(id, (counts.exists(id) ? counts.get(id) : 0) + 1);
			}
		var list = [for (n in counts) n];
		list.sort((a, b) -> a - b);
		return list;
	}

	function cleanOnce(always:Bool):Void {
		var dir = "fixtures/workers/once/out";
		if (FileSystem.exists(dir))
			for (f in FileSystem.readDirectory(dir))
				FileSystem.deleteFile(dir + "/" + f);
		else
			FileSystem.createDirectory(dir);
		if (always)
			sys.io.File.saveContent(dir + "/always", "");
	}

	/** With 1 worker, a run stopped at its limit is run once more at three times it: the second run decides. **/
	function testOneWorkerGivesAStoppedRunASecondTry() {
		cleanOnce(false);
		Assert.equals(0, runWith("workers/once", 1));
		var runs = runsOf("workers/once");
		Assert.isTrue(runs.length >= 2, "" + runs);
		for (n in runs)
			Assert.equals(2, n);
		Assert.equals(0, linesWith("hxmutate: alone: ").length);
		Assert.equals(-1, statusesOf("workers/once").join(" ").indexOf("Timeout"));
	}

	/** With 1 worker, a mutant that never ends is stopped twice: at its limit and at three times it. **/
	function testOneWorkerStopsAMutantThatNeverEndsTwice() {
		cleanOnce(true);
		Assert.equals(0, runWith("workers/once", 1));
		for (n in runsOf("workers/once"))
			Assert.equals(2, n);
		Assert.equals(0, linesWith("hxmutate: alone: ").length);
		Assert.isTrue(statusesOf("workers/once").join(" ").indexOf("Timeout") >= 0);
	}

	/**
		With 2 workers a run stopped at its limit isn't run again while the others go on: it is a `Timeout` and
		the check alone is the second run. The verdicts are those of 1 worker.
	**/
	function testManyWorkersLeaveAStoppedRunToTheCheckAlone() {
		cleanOnce(false);
		Assert.equals(0, runWith("workers/once", 1));
		var one = statusesOf("workers/once");
		cleanOnce(false);
		Assert.equals(0, runWith("workers/once", 2));
		var runs = runsOf("workers/once");
		Assert.isTrue(runs.length >= 2, "" + runs);
		for (n in runs)
			Assert.equals(2, n);
		// Had the first run been run again at once, nothing would have been left to check alone.
		Assert.isTrue(linesWith("(was Timeout)").length >= 2, out.join("\n"));
		Assert.same(one, statusesOf("workers/once"));
	}

	/** With 2 workers a mutant that never ends is stopped twice (at its limit, then alone at three times it), not four times. **/
	function testManyWorkersStopAMutantThatNeverEndsTwice() {
		cleanOnce(true);
		Assert.equals(0, runWith("workers/once", 2));
		var runs = runsOf("workers/once");
		Assert.isTrue(runs.length >= 2, "" + runs);
		for (n in runs)
			Assert.equals(2, n);
		for (l in linesWith("hxmutate: alone: "))
			Assert.stringContains("alone: Timeout (was Timeout)", l);
		Assert.isTrue(linesWith("hxmutate: alone: ").length >= 2, out.join("\n"));
	}

	/** Without `perTest` a failing load round halves the workers, down to 1. **/
	function testWithoutPerTestTheWorkersAreHalved() {
		Assert.equals(0, runWith("workers/lockall", 1));
		var alone = statusesOf("workers/lockall");
		Assert.equals(0, runWith("workers/lockall", 4));
		Assert.contains("hxmutate: the tests fail when 4 run at once: using 2 workers", out);
		Assert.contains("hxmutate: the tests fail when 2 run at once: using 1 worker", out);
		Assert.equals(0, linesWith("hxmutate: alone: ").length);
		Assert.same(alone, statusesOf("workers/lockall"));
	}

	function assertNoLoadLines() {
		for (l in out) {
			Assert.equals(-1, l.indexOf("under load"), l);
			Assert.equals(-1, l.indexOf("run at once"), l);
			Assert.equals(-1, l.indexOf("hxmutate: alone"), l);
		}
	}

	function linesWith(text:String):Array<String> {
		return [for (l in out) if (l.indexOf(text) >= 0) l];
	}

	function runWith(fixture:String, workers:Int):Int {
		var dir = "fixtures/" + fixture + "/out";
		if (FileSystem.exists(dir + "/lock.txt"))
			FileSystem.deleteFile(dir + "/lock.txt");
		if (!FileSystem.exists(dir))
			FileSystem.createDirectory(dir);
		out = [];
		err = [];
		return Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: workers});
	}

	/** `ID STATUS` for each mutant of the report, by file and then in the report's order. **/
	function statusesOf(fixture:String):Array<String> {
		var r = report(fixture);
		var files = Reflect.fields(r.files);
		files.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		var list = [];
		for (f in files)
			for (m in (Reflect.field(r.files, f).mutants : Array<Dynamic>))
				list.push(m.id + " " + m.status);
		return list;
	}
}
