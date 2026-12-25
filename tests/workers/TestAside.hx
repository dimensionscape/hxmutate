package workers;

import hxmutate.runner.Runner;
import hxmutate.runner.Selection;
import hxmutate.runner.Selection.Choice;
import hxmutate.runner.Selection.Selected;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	`time.md`, "Only the doubtful tests run again". In `fixtures/workers/aside` no mutant changes a test's result:
	`out/script` says which test fails or hangs in which of a mutant's runs, and every run leaves the list of its tests.
	`PartTest` has the tests A, B, C and D, in that order, and `OtherTest` has Other. `AfterTest` (After) depends on `OneTest` (One).
**/
class TestAside extends FixtureTest {
	static inline var FIXTURE = "workers/aside";
	static inline var OUT = "fixtures/workers/aside/out";

	/** B fails under load with every mutant. The other tests go on at once, and at the end B alone runs again. **/
	function testOnlyTheTestThatFailedRunsAgain() {
		runScript("round:B;fail:B:1");
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals(3, runs.length, show(m.id));
			Assert.equals("B", last(runs[0]));
			Assert.isFalse(has(runs[1], "B"), show(m.id));
			Assert.isTrue(has(runs[1], "C") && has(runs[1], "D"), show(m.id));
			Assert.isTrue(has(runs[0].concat(runs[1]), "Other"), show(m.id));
			Assert.same(["B"], runs[2]);
			Assert.equals("Survived", m.status);
			Assert.isNull(m.killedBy);
		}
		Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
		Assert.equals(1, unmutated("B"), "on its own with no mutant, once for all the mutants");
	}

	/** A class whose tests all passed doesn't run again when the run goes on. **/
	function testAClassThatHasPassedDoesNotRunAgain() {
		runScript("round:B;fail:B:1");
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals(1, [for (r in runs) if (has(r, "Other")) r].length, show(m.id));
		}
	}

	/** B failed under load, and C kills the mutant: B isn't checked. **/
	function testAFailedTestIsNotCheckedWhenAnotherTestKills() {
		runScript("round:B;fail:B:1;fail:C:*");
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["PartTest.testC"], m.killedBy);
			Assert.equals(1, [for (r in runsOf(m.id)) if (has(r, "B")) r].length, show(m.id));
		}
	}

	/** B ran out of time, and C kills the mutant: B decides between `Killed` and `Timeout`. **/
	function testATestThatRanOutOfTimeIsCheckedWhenAnotherTestKills() {
		runScript("hang:B:1;fail:C:*");
		Assert.equals(mutants().length, linesWith("alone: Killed (was Timeout)").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["PartTest.testC"], m.killedBy);
			Assert.same(["B"], last(runsOf(m.id)));
		}

		runScript("hang:B:*;fail:C:*");
		Assert.equals(mutants().length, linesWith("alone: Timeout (was Timeout)").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Timeout", m.status);
			Assert.isNull(m.killedBy);
		}
	}

	/** One test that never ends: the others still run, and the test alone decides. **/
	function testATestThatRanOutOfTimeRunsAloneAgain() {
		runScript("hang:B:1");
		Assert.equals(mutants().length, linesWith("alone: Survived (was Timeout)").length, out.join("\n"));
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals(3, runs.length, show(m.id));
			Assert.isTrue(has(runs[1], "D") && !has(runs[1], "B"), show(m.id));
			Assert.same(["B"], runs[2]);
			Assert.equals("Survived", m.status);
		}
	}

	/** After three timeouts the mutant's run stops, and the first of the three decides when it runs out of time again. **/
	function testThreeTimeoutsStopTheRun() {
		runScript("hang:A:*;hang:B:*;hang:C:*");
		Assert.equals(mutants().length, linesWith("alone: Timeout (was Timeout)").length, out.join("\n"));
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Timeout", m.status);
			Assert.equals(4, runs.length, show(m.id));
			Assert.isFalse(has(Lambda.flatten(runs), "D"), show(m.id));
			Assert.same(["A"], runs[3]);
		}
	}

	/** When the first of the three passes alone, the other two and the tests that never ran follow. **/
	function testAfterThreeTimeoutsTheOtherTestsFollow() {
		runScript("hang:A:1;hang:B:1;hang:C:1");
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Survived", m.status, show(m.id));
			Assert.same([["A"], ["B"], ["C"]], runs.slice(3, 6), show(m.id));
			Assert.isTrue(has(Lambda.flatten(runs.slice(6)), "D"), show(m.id));
		}

		// D fails with every mutant: a kill that only the runs at the end can find.
		runScript("hang:A:1;hang:B:1;hang:C:1;fail:D:*");
		Assert.equals(mutants().length, linesWith("alone: Killed (was Timeout)").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["PartTest.testD"], m.killedBy);
		}
	}

	/** C passes only after A: on its own with no mutant it fails, so its class runs in its place. **/
	function testATestThatNeedsAnotherRunsWithItsClass() {
		runScript("round:C;fail:C:1;needs:C:A");
		Assert.equals(1, unmutated("C"), "tried once, for all the mutants");
		for (m in mutants()) {
			Assert.equals("Survived", m.status, show(m.id));
			Assert.same(["A", "B", "C", "D"], last(runsOf(m.id)));
		}
	}

	/** C needs B, and B is set aside: C fails for want of B, and that's no kill. **/
	function testATestThatNeedsTheOneSetAsideKillsNothing() {
		for (script in ["round:B;fail:B:1;needs:C:B", "hang:B:1;needs:C:B"]) {
			runScript(script);
			for (m in mutants()) {
				Assert.equals("Survived", m.status, show(m.id));
				Assert.isNull(m.killedBy);
			}
			Assert.equals(0, linesWith("more test").length, "C isn't unreliable: " + out.join("\n"));
		}
	}

	/** Alone, B fails twice: a real kill. Once only: the last run decides. **/
	function testATestThatFailsAloneRunsOnceMore() {
		runScript("round:B;fail:B:*");
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Killed", m.status);
			Assert.same(["PartTest.testB"], m.killedBy);
			Assert.same([["B"], ["B"]], runs.slice(runs.length - 2), show(m.id));
		}

		runScript("round:B;fail:B:1,2");
		for (m in mutants())
			Assert.equals("Survived", m.status, show(m.id));
	}

	/** C's class runs in its place, and there A fails: one more run, and that run decides. **/
	function testAnotherTestThatFailsAloneRunsOnceMore() {
		runScript("round:C;fail:C:1;needs:C:A;fail:A:3");
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Survived", m.status, show(m.id));
			Assert.same([["A"], ["A", "B", "C", "D"]], runs.slice(runs.length - 2), show(m.id));
		}

		runScript("round:C;fail:C:1;needs:C:A;fail:A:3,4");
		for (m in mutants()) {
			Assert.equals("Killed", m.status, show(m.id));
			Assert.same(["PartTest.testA"], m.killedBy);
		}
	}

	/** B kills each mutant twice, and then fails with no mutant too: it is checked alone, and the tests that B's failure kept from running follow. **/
	function testAfterAKillThatDoesNotStandTheOtherTestsFollow() {
		var script = "round:Other;fail:B:1,2;again:B";
		runScript(script);
		Assert.equals(1, linesWith("hxmutate: 1 more test is unreliable under load: PartTest.testB").length, out.join("\n"));
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Survived", m.status, show(m.id));
			Assert.same(["B"], runs[runs.length - 2], show(m.id));
			Assert.isTrue(has(last(runs), "C") && has(last(runs), "D") && !has(last(runs), "B"), show(m.id));
		}

		// D would have killed the mutants: only the last runs can tell.
		runScript('$script;fail:D:*');
		for (m in mutants()) {
			Assert.equals("Killed", m.status, show(m.id));
			Assert.same(["PartTest.testD"], m.killedBy);
		}
	}

	/** The same, with a test that ran out of time before: both are checked. **/
	function testATimeoutAndAKillThatDoesNotStand() {
		runScript("round:Other;hang:A:1;fail:B:1,2;again:B");
		Assert.equals(mutants().length, linesWith("alone: Survived (was Timeout)").length, out.join("\n"));
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Survived", m.status, show(m.id));
			Assert.isNull(m.killedBy);
			// The two one after the other, and the tests that B kept from running before them or after.
			var lists = " | " + [for (r in runs) r.join(" ")].join(" | ") + " | ";
			Assert.isTrue(lists.indexOf(" | A | B | ") >= 0, show(m.id));
			Assert.isTrue(has(Lambda.flatten(runs), "D"), show(m.id));
		}
	}

	/** One is set aside, and After, which can't run without it, brings it back: every test of the mutant runs again. **/
	function testATestThatCannotBeLeftOut() {
		runScript("round:One;fail:One:1,2");
		for (m in mutants()) {
			var again = last(runsOf(m.id));
			Assert.equals("Survived", m.status, show(m.id));
			Assert.equals(7, again.length, show(m.id));
		}
	}

	/** The program ends in B: B is the test that failed. **/
	function testACrashSetsItsTestAside() {
		runScript("round:B;exit:B:1");
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Survived", m.status);
			Assert.isNull(m.statusReason);
			Assert.equals(3, runs.length, show(m.id));
			Assert.same(["B"], runs[2]);
		}
	}

	/** With one worker nothing is set aside: every run has the tests from the first on. **/
	function testWithOneWorkerNothingIsSetAside() {
		runScript("hang:B:1", 1);
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			var runs = runsOf(m.id);
			Assert.equals("Survived", m.status);
			Assert.equals(2, runs.length, show(m.id));
			Assert.isTrue(has(runs[1], "A") && has(runs[1], "B"), show(m.id));
		}
	}

	function selected(tests = ""):Selected {
		var observed = {
			tests: [
				{name: "a.A.one", seconds: 1.0, ids: []},
				{name: "a.A.two", seconds: 2.0, ids: []},
				{name: "B.b", seconds: 4.0, ids: []},
				{name: "C.c", seconds: 8.0, ids: []}
			],
			outside: [],
			depends: ["a.A" => ["B"]],
			baselineSeconds: 20.0
		};
		var cfg = hxmutate.runner.Config.parse('{"hxml": "test.hxml"$tests}');
		return {choices: new Map(), observed: observed, cfg: cfg, picked: Selection.pickedBy(observed, cfg.tests)};
	}

	/** The tests a choice runs, by name: its classes and methods, or all that `tests` picks. **/
	function testTheTestsOfAChoice() {
		function choice(all:Bool, patterns:Array<String>):Choice
			return {all: all, ignored: false, patterns: patterns, seconds: 0, reachedBy: []};
		Assert.same(["a.A.one", "a.A.two", "C.c"], Selection.testsOf(choice(false, ["C.*", "a.A.*"]), selected()));
		Assert.same(["a.A.two", "B.b"], Selection.testsOf(choice(false, ["a.A.two", "B.b"]), selected()));
		Assert.same(["a.A.one", "a.A.two", "B.b", "C.c"], Selection.testsOf(choice(true, []), selected()));
		Assert.same(["a.A.two", "B.b", "C.c"], Selection.testsOf(choice(true, []), selected(', "tests": ["*", "!*.one"]')));
	}

	/** Its time has the classes it depends on, which run whole; one that has a test in the choice runs only that. **/
	function testAChoiceOfSomeTests() {
		var c = Selection.only(["a.A.two"], selected());
		Assert.isFalse(c.all);
		Assert.same(["a.A.two"], c.patterns);
		Assert.floatEquals(6, c.seconds);
		Assert.floatEquals(12, Selection.only(["B.b", "C.c"], selected()).seconds);
	}

	/** Runs the fixture with `script`, by default with 2 workers. **/
	function runScript(script:String, workers = 2):Void {
		var saved = "fixtures/" + FIXTURE + "/.hxmutate/saved.jsonl";
		if (FileSystem.exists(saved))
			FileSystem.deleteFile(saved);
		if (FileSystem.exists(OUT))
			for (f in FileSystem.readDirectory(OUT))
				FileSystem.deleteFile(OUT + "/" + f);
		else
			FileSystem.createDirectory(OUT);
		File.saveContent(OUT + "/script", script);
		out = [];
		err = [];
		Assert.equals(0, Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: workers}), err.join("\n"));
		Assert.isTrue(mutants().length >= 2, out.join("\n"));
	}

	function mutants():Array<Dynamic> {
		var r = report(FIXTURE);
		return Lambda.flatten([for (f in Reflect.fields(r.files)) (Reflect.field(r.files, f).mutants : Array<Dynamic>)]);
	}

	/** The tests of each run of mutant `id`, in the order of the runs. **/
	function runsOf(id:String):Array<Array<String>> {
		var runs = [], k = 1;
		while (FileSystem.exists('$OUT/mutant-$id-$k'))
			runs.push(File.getContent('$OUT/mutant-$id-${k++}').split(" "));
		return runs;
	}

	/** How many runs with no mutant had exactly these tests. **/
	function unmutated(tests:String):Int
		return [for (f in FileSystem.readDirectory(OUT)) if (f.startsWith("none-") && File.getContent('$OUT/$f') == tests) f].length;

	function show(id:String):String
		return [for (r in runsOf(id)) r.join(" ")].join(" | ") + "\n" + out.join("\n");

	static function has(tests:Array<String>, name:String):Bool
		return tests.indexOf(name) >= 0;

	static function last<T>(list:Array<T>):T
		return list[list.length - 1];

	function linesWith(text:String):Array<String>
		return [for (l in out) if (l.indexOf(text) >= 0) l];
}
