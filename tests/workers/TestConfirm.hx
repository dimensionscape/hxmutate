package workers;

import hxmutate.runner.Load;
import hxmutate.runner.Load.Loaded;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Runner;
import hxmutate.runner.Selection;
import hxmutate.runner.Selection.Selected;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	Kills confirmed, and the last run of a kill alone (`workers.md`). In `fixtures/workers/confirm` no mutant
	changes a test's result: `out/mode` says which of a mutant's runs go wrong and how (`fail:1,3`), and each run leaves
	a mark. `RoundTest` fails in the load round, so the round names a test and kills are confirmed.
**/
class TestConfirm extends FixtureTest {
	var home:String;

	static inline var FIXTURE = "workers/confirm";
	static inline var OUT = "fixtures/workers/confirm/out";
	static inline var MORE = "hxmutate: 1 more test is unreliable under load: LoadTest.testLoad";

	/** The run against the class passes: the test is named, once, and the mutant survives alone. **/
	function testAKillThatDoesNotHappenAgainIsCheckedAlone() {
		confirmWith("fail:1");
		Assert.contains("hxmutate: 1 test is unreliable under load: RoundTest.testRound", out);
		Assert.equals(1, linesWith(MORE).length, out.join("\n"));
		Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
		var confirmed = 0;
		for (m in mutants()) {
			Assert.equals("Survived", m.status);
			Assert.isNull(m.killedBy);
			// A mutant killed by the test once it is named goes to the check alone and is not confirmed.
			if (runs("load", m.id) == 3) {
				confirmed++;
				Assert.isFalse(alsoRanRound(m.id, 2), "the second run is of LoadTest alone");
			} else
				Assert.equals(2, runs("load", m.id));
			Assert.isFalse(alsoRanRound(m.id, runs("load", m.id)), "alone, only the test in doubt runs");
		}
		Assert.isTrue(confirmed >= 1);
		Assert.equals(1, copies("load"), "with no confirmed kill no class runs again");
	}

	/** A test that fails twice kills the mutant: nothing is named and nothing is checked alone. **/
	function testAKillThatHappensAgainStands() {
		confirmWith("fail:1,2");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["LoadTest.testLoad"], m.killedBy);
			Assert.equals(2, runs("load", m.id));
		}
		Assert.equals(2, copies("load"), "its class runs once more, however many mutants it killed");
		Assert.equals(1, copies("round"), "and no other class");
	}

	/** The confirming runs failed for the same reason as the first ones: copies of the class with no mutant fail too, so the test is named and its kills are checked alone. **/
	function testAConfirmedKillByATestWhoseCopiesFailTogetherIsCheckedAlone() {
		for (how in ["together", "quit"]) {
			confirmWith('fail:1,2;$how:2');
			Assert.equals(1, linesWith(MORE).length, out.join("\n"));
			Assert.isTrue(out.indexOf(MORE) < out.indexOf(linesWith(" to check again, alone")[0]), "named before any verdict is checked alone");
			Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
			for (m in mutants()) {
				Assert.equals("Survived", m.status);
				Assert.isNull(m.killedBy);
				Assert.isNull(m.statusReason);
				Assert.equals(3, runs("load", m.id));
			}
			Assert.equals(2, copies("load"));
			Assert.equals(1, copies("round"));
		}
	}

	/** Alone a real kill fails again, twice: it stays `Killed`. **/
	function testAKillByATestWhoseCopiesFailTogetherCanStillBeReal() {
		confirmWith("fail:1,2,3,4;together:2");
		Assert.equals(mutants().length, linesWith("alone: Killed (was Killed)").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["LoadTest.testLoad"], m.killedBy);
			Assert.equals(4, runs("load", m.id));
		}
	}

	/** Only the kills of the test that failed: one by another test of its class stands. **/
	function testAKillByAnotherTestOfTheClassStands() {
		confirmWith("fail:1;other:2;together:2");
		Assert.equals(1, linesWith(MORE).length, out.join("\n"));
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["LoadTest.testOther"], m.killedBy);
			Assert.equals(2, runs("load", m.id));
		}
	}

	/** A run stopped before its classes ran again: the run that continues it has every result, and runs the classes. **/
	function testAStoppedRunLeavesTheClassesToTheNext() {
		for (kill in ["fail:1,2", "exit:1,2"]) {
			// The 3rd copy is the next run's load round, and the 4th is its class's.
			var name = kill == "fail:1,2" ? MORE : MORE.replace("testLoad", "testOther");
			var mode = kill == "fail:1,2" ? 'together:2,4' : 'leave:2,4';
			start('$kill;$mode');
			var stopped = false;
			try {
				Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> {
					out.push(s);
					if (s == name)
						throw "stop";
				}, s -> err.push(s), {concurrency: 2});
			} catch (e:Dynamic) {
				stopped = Std.string(e) == "stop";
			}
			Sys.setCwd(home);
			Assert.isTrue(stopped, "the run was stopped: " + out.join("\n"));
			out = [];
			Assert.equals(0, Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: 2}), err.join("\n"));
			Assert.equals(1, linesWith("hxmutate: continuing: ").length, out.join("\n"));
			Assert.contains("hxmutate: 0 mutants to run", out);
			Assert.equals(1, linesWith(name).length, out.join("\n"));
			Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
			for (m in mutants()) {
				Assert.equals("Survived", m.status);
				Assert.equals(3, runs("load", m.id), "two runs before the stop, and one alone");
			}
		}
	}

	/** A run stopped at its limit is no failure of the test it was in; the tests that failed before are. **/
	function testWhatFailedInARound() {
		var dir = OUT + "/rounds";
		FileSystem.createDirectory(dir);
		File.saveContent(dir + "/results-1.txt", "start\tA.a\ntest\tA.a\tpass\nstart\tB.b\n");
		File.saveContent(dir + "/results-2.txt", "start\tC.c\ntest\tC.c\tfail\nstart\tA.a\n");
		File.saveContent(dir + "/results-3.txt", "start\tB.b\ntest\tB.b\tfail\nstart\tD.d\n");
		File.saveContent(dir + "/results-4.txt", "start\tE.e\ntest\tE.e\tpass\n");
		var plan:hxmutate.runner.Plan.PlanData = cast {workDir: dir};
		function ended(code:Null<Int>, timedOut:Bool):hxmutate.runner.Exec.ExecResult
			return {code: code, timedOut: timedOut, stdout: "", stderr: "", seconds: 1};
		Assert.same(["B.b", "C.c"], Load.failures(plan, [ended(3, false), ended(null, true), ended(null, true), ended(0, false)]));
		for (f in FileSystem.readDirectory(dir))
			FileSystem.deleteFile(dir + "/" + f);
		FileSystem.deleteDirectory(dir);
	}

	/** Any test that fails in the second run confirms the kill, and `killedBy` is the test of the last run. **/
	function testAnotherTestOfTheClassConfirmsTheKill() {
		confirmWith("fail:1;other:2");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["LoadTest.testOther"], m.killedBy);
			Assert.equals(2, runs("load", m.id));
		}
	}

	/** The test the program ends in the middle of is the one that failed: its class runs again, and it is named when that passes. **/
	function testACrashIsAFailureOfTheTestItHappensIn() {
		confirmWith("exit:1");
		Assert.equals(1, linesWith("hxmutate: 1 more test is unreliable under load: LoadTest.testOther").length, out.join("\n"));
		Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
		var confirmed = 0;
		for (m in mutants()) {
			Assert.equals("Survived", m.status);
			Assert.isNull(m.statusReason);
			// Alone, testOther runs without testLoad, which leaves the mark: it passes without it.
			if (runs("load", m.id) == 2) {
				confirmed++;
				Assert.isFalse(alsoRanRound(m.id, 2), "the second run is of LoadTest alone");
			} else
				Assert.equals(1, runs("load", m.id));
		}
		Assert.isTrue(confirmed >= 1);
	}

	/** The report says of a crash what it always has: no test failed (`coverage.md`, "Tests in the report"). **/
	function testACrashThatHappensAgainStands() {
		confirmWith("exit:1,2");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.isNull(m.killedBy);
			Assert.equals("exit status 3, no test failed", m.statusReason);
			Assert.equals(2, runs("load", m.id));
			Assert.isFalse(alsoRanRound(m.id, 2), "the second run is of LoadTest alone");
		}
	}

	/** A second run that ends in the first test of the class has a test that failed: it isn't run again with every test. **/
	function testACrashInTheFirstTestOfTheClassConfirmsTheKill() {
		confirmWith("fail:1;die:2");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.isNull(m.killedBy);
			Assert.equals("exit status 3, no test failed", m.statusReason);
			Assert.equals(2, runs("load", m.id));
			Assert.isFalse(alsoRanRound(m.id, 2), "the second run is of LoadTest alone");
		}
	}

	/** An exit with an error after the last test names no test: the same tests run again, and the mutant alone when they pass. **/
	function testAnExitAfterTheLastTestRunsTheSameTestsAgain() {
		confirmWith("after:1");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Survived", m.status);
			Assert.isNull(m.statusReason);
			Assert.equals(3, runs("load", m.id));
			Assert.isTrue(alsoRanRound(m.id, 2), "the same tests as before");
		}

		confirmWith("after:1,2");
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.isNull(m.killedBy);
			Assert.equals("exit status 3, no test failed", m.statusReason);
			Assert.equals(2, runs("load", m.id));
		}
		Assert.equals(1, copies("load"), "no test failed, so there is no class to run again");
	}

	/** A program that ends in a test of the round names that test, and the run goes on with its workers. **/
	function testACrashInTheRoundNamesTheTest() {
		confirmWith("crash");
		Assert.contains("hxmutate: 1 test is unreliable under load: RoundTest.testRound", out);
		Assert.equals(0, linesWith("run at once: using").length, out.join("\n"));
		for (m in mutants())
			Assert.equals("Survived", m.status);
	}

	/** Alone it fails again: one more run, and that run decides. **/
	function testAKillAloneIsRunOnceMore() {
		confirmWith("fail:1,3");
		var most = 0;
		for (m in mutants()) {
			Assert.equals("Survived", m.status);
			most = runs("load", m.id) > most ? runs("load", m.id) : most;
		}
		Assert.equals(4, most);
		Assert.equals(mutants().length, linesWith("hxmutate: alone: ").length, "one line for each: " + out.join("\n"));

		confirmWith("fail:1,3,4");
		var killed = 0;
		for (m in mutants())
			if (runs("load", m.id) == 4) {
				killed++;
				Assert.equals("Killed", m.status);
				Assert.same(["LoadTest.testLoad"], m.killedBy);
			} else
				Assert.equals("Survived", m.status);
		Assert.isTrue(killed >= 1);
		Assert.equals(killed, linesWith("alone: Killed (was Killed)").length, out.join("\n"));
	}

	/** However it failed alone: a crash, or an exit after the last test. Another test of its class is in `TestAside`. **/
	function testAnyFailureAloneIsRunOnceMore() {
		for (how in ["die", "after"]) {
			confirmWith('fail:1;$how:3');
			var most = 0;
			for (m in mutants()) {
				Assert.equals("Survived", m.status, '$how: ' + out.join("\n"));
				Assert.isNull(m.statusReason);
				most = runs("load", m.id) > most ? runs("load", m.id) : most;
			}
			Assert.equals(4, most);
		}

		confirmWith("fail:1;die:3,4");
		for (m in mutants())
			if (runs("load", m.id) == 4) {
				Assert.equals("Killed", m.status);
				Assert.isNull(m.killedBy);
				Assert.equals("exit status 3, no test failed", m.statusReason);
			} else
				Assert.equals("Survived", m.status);
		Assert.isTrue(linesWith("alone: Killed (was Killed)").length >= 1, out.join("\n"));
	}

	/** The round names no test: a kill stands after one run. **/
	function testWithNoUnreliableTestAKillStandsAsItIs() {
		confirmWith("quiet;fail:1,2,3");
		Assert.equals(0, linesWith("unreliable").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.equals(1, runs("load", m.id));
		}
		Assert.equals(1, copies("load"));
	}

	function testTheMoreLine() {
		Assert.equals("hxmutate: 1 more test is unreliable under load: media.FadeTest.testFadeOut", Load.moreLine("media.FadeTest.testFadeOut"));
	}

	/** A kill with no failing test that didn't happen again is checked alone, and so isn't saved before it is. So is a crash in an unreliable test. **/
	function testAnUnconfirmedKillIsSuspect() {
		var load:Loaded = {
			workers: 4,
			shared: true,
			seconds: 1,
			scale: 1,
			unreliable: ["A.a"],
			unconfirmed: ["x" => true],
			aloneTimeout: 1
		};
		function killed(id:String, ?endedIn:String):MutantResult
			return {
				id: id,
				file: "f.hx",
				mutatorName: "M",
				replacement: "r",
				location: {start: {line: 1, column: 1}, end: {line: 1, column: 2}},
				status: "Killed",
				endedIn: endedIn
			};
		Assert.isTrue(Load.suspect(load, killed("x")));
		Assert.isFalse(Load.suspect(load, killed("y")));
		Assert.isTrue(Load.suspect(load, killed("y", "A.a")));
		Assert.isFalse(Load.suspect(load, killed("y", "B.b")));
	}

	/** The class of the test, whole whatever `testSelection` is, with the classes it depends on, and only the tests `tests` picks. **/
	function testTheChoiceOfOneClass() {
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
		function selected(tests:String):Selected {
			var cfg = hxmutate.runner.Config.parse('{"hxml": "test.hxml", "testSelection": "method"$tests}');
			return {choices: new Map(), observed: observed, cfg: cfg, picked: Selection.pickedBy(observed, cfg.tests)};
		}
		var c = Selection.classOnly("a.A.two", selected(""));
		Assert.isFalse(c.all);
		Assert.same(["a.A.*", "B.*"], c.patterns);
		Assert.floatEquals(7, c.seconds);
		Assert.same(["a.A.two", "B.b"], Selection.classOnly("a.A.two", selected(', "tests": ["*", "!*.one"]')).patterns);
	}

	/** Runs the fixture with 2 workers; `mode` says which of each mutant's runs fail. **/
	function confirmWith(mode:String):Void {
		start(mode);
		Assert.equals(0, Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: 2}), err.join("\n"));
		Assert.isTrue(mutants().length >= 2);
	}

	/** Takes the marks of the last run away and writes `mode`. **/
	function start(mode:String):Void {
		home = Sys.getCwd();
		var saved = "fixtures/" + FIXTURE + "/.hxmutate/saved.jsonl";
		if (FileSystem.exists(saved))
			FileSystem.deleteFile(saved);
		if (FileSystem.exists(OUT))
			for (f in FileSystem.readDirectory(OUT))
				FileSystem.deleteFile(OUT + "/" + f);
		else
			FileSystem.createDirectory(OUT);
		File.saveContent(OUT + "/mode", mode);
		out = [];
		err = [];
	}

	function mutants():Array<Dynamic> {
		var r = report(FIXTURE);
		var list:Array<Dynamic> = [];
		for (f in Reflect.fields(r.files))
			list = list.concat(Reflect.field(r.files, f).mutants);
		return list;
	}

	/** How many runs of mutant `id` got as far as test `name`. **/
	function runs(name:String, id:String):Int {
		return [for (f in FileSystem.readDirectory(OUT)) if (f.startsWith('$name-$id-')) f].length;
	}

	/** How many copies with no mutant got as far as test `name` on worker 2: 1 in the load round, and 1 each time its class runs again. **/
	function copies(name:String):Int {
		return [for (f in FileSystem.readDirectory(OUT)) if (f.startsWith('copy-$name-2-')) f].length;
	}

	/** Whether run `k` of `LoadTest` with mutant `id` ran `RoundTest` too: both marks have the program's stamp. **/
	function alsoRanRound(id:String, k:Int):Bool {
		var stamp = File.getContent('$OUT/load-$id-$k');
		return [for (f in FileSystem.readDirectory(OUT)) if (f.startsWith('round-$id-') && File.getContent('$OUT/$f') == stamp) f].length == 1;
	}

	function linesWith(text:String):Array<String> {
		return [for (l in out) if (l.indexOf(text) >= 0) l];
	}
}
