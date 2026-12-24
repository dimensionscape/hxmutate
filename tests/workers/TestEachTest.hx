package workers;

import hxmutate.runner.Exec;
import hxmutate.runner.Runner;
import hxmutate.runner.TestClock;
import sys.FileSystem;
import sys.io.File;
import sys.thread.Mutex;
import utest.Assert;

/** `time.md`, "A time limit for each test": `TestClock`, and runs of `workers/each`, where a quick test never ends with a mutant active. **/
class TestEachTest extends FixtureTest {
	static inline var FILE = "bin/each-results.txt";

	final files = new Mutex();
	var time = 0.0;

	function clock(text:String):TestClock {
		if (!FileSystem.exists("bin"))
			FileSystem.createDirectory("bin");
		File.saveContent(FILE, text);
		time = 100;
		return new TestClock(FILE, {seconds: ["A.quick" => 0.1, "A.slow" => 4.0], factor: 1.5, plus: 5}, () -> time);
	}

	function add(text:String):Void {
		var f = File.append(FILE, true);
		f.writeString(text);
		f.close();
	}

	/** The time in the baseline × the factor + the rest: 5.15 s for a test of 0.1 s, 11 s for one of 4 s. **/
	function testATestIsLateAfterItsOwnLimit() {
		var c = clock("start\tA.quick\n");
		Assert.isFalse(c.late(files));
		time += 5.1;
		Assert.isFalse(c.late(files));
		time += 0.1;
		Assert.isTrue(c.late(files));

		c = clock("start\tA.slow\n");
		Assert.isFalse(c.late(files));
		time += 10.9;
		Assert.isFalse(c.late(files));
		time += 0.2;
		Assert.isTrue(c.late(files));
	}

	/** The time counts from the start of the test that runs now, and between two tests nothing is timed. **/
	function testEachTestStartsTheClockAgain() {
		var c = clock("depends\tA\tB\nstart\tA.quick\n");
		Assert.isFalse(c.late(files));
		time += 4;
		add("test\tA.quick\tpass\t0.1\nstart\tA.slow\n");
		Assert.isFalse(c.late(files));
		time += 5;
		Assert.isFalse(c.late(files));
		add("test\tA.slow\tpass\t9\n");
		Assert.isFalse(c.late(files));
		time += 1000;
		Assert.isFalse(c.late(files));
	}

	/** No file yet, half a line, and a test the baseline didn't have: nothing to time. **/
	function testWhatHasNoLimit() {
		var c = clock("start\tA.qui");
		Assert.isFalse(c.late(files));
		time += 1000;
		Assert.isFalse(c.late(files));
		add("ck\n");
		Assert.isFalse(c.late(files));
		time += 6;
		Assert.isTrue(c.late(files));

		c = clock("start\tNew.test\n");
		Assert.isFalse(c.late(files));
		time += 1000;
		Assert.isFalse(c.late(files));

		c = clock("");
		FileSystem.deleteFile(FILE);
		Assert.isFalse(c.late(files));
	}

	/** A `--cmd` line that ends well in the middle of a test isn't the next one's test. **/
	function testTheNextCommandStartsWithNoTest() {
		var c = clock("start\tA.quick\n");
		c.begin(files);
		time += 1000;
		Assert.isFalse(c.late(files));
	}

	/** With a clock, `Exec.run` stops the process at the test's limit, long before its own. **/
	function testARunIsStoppedAtItsTestsLimit() {
		File.saveContent(FILE, "start\tA.quick\n");
		var c = new TestClock(FILE, {seconds: ["A.quick" => 0.1], factor: 1, plus: 0.4});
		var windows = Sys.systemName() == "Windows";
		// `begin` forgets a test that started before the run, so the line comes after it.
		File.saveContent(FILE, "");
		sys.thread.Thread.create(() -> {
			Sys.sleep(0.3);
			add("start\tA.quick\n");
		});
		var r = Exec.run(windows ? "ping" : "sleep", windows ? ["-n", "30", "127.0.0.1"] : ["30"], 25, null, null, null, c);
		Assert.isTrue(r.timedOut);
		Assert.isNull(r.code);
		Assert.isTrue(r.seconds < 15, "" + r.seconds);
	}

	/** The last run of a mutant has three times the limit: 10.5 s and more for the whole run, because of the slow test, and 1.5 s for the quick test. **/
	function checkRun(config:Null<String>, workers:Int, slowOnly:Bool) {
		out = [];
		err = [];
		Assert.equals(0, Runner.run("fixtures/workers/each", Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: workers, config: config}), err.join("\n"));
		var stopped = 0, survived = 0;
		for (m in (Reflect.field(report("workers/each").files, "src/Size.hx").mutants:Array<Dynamic>)) {
			if (m.status == "Timeout") {
				stopped++;
				Assert.isTrue(m.duration < 10000, 'stopped after ${m.duration} ms');
			} else {
				Assert.equals("Survived", m.status);
				survived++;
			}
		}
		Assert.isTrue(stopped > 0, out.join("\n"));
		// The slow test has its two seconds and more: a mutant that only it reaches isn't stopped.
		Assert.equals(slowOnly, survived > 0, out.join("\n"));
	}

	function testAQuickTestThatNeverEndsIsStoppedEarly()
		checkRun(null, 1, true);

	/** Stopped once in the round of runs, and once in the check alone. **/
	function testTheCheckAloneHasTheLimitToo() {
		checkRun(null, 2, true);
		Assert.isTrue(Lambda.exists(out, l -> l.indexOf("alone: Timeout (was Timeout)") >= 0), out.join("\n"));
	}

	/** With no tests picked for a mutant, every run has the quick test. **/
	function testTheOtherAnalysesHaveTheLimitToo() {
		checkRun("hxmutate.all.json", 1, false);
		checkRun("hxmutate.off.json", 1, false);
	}
}
