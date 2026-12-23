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
	changes a test's result: `out/mode` says which of a mutant's runs fail (`fail:1,3`), and each run leaves a mark.
	`RoundTest` fails in the load round, so the round names a test and kills are confirmed.
**/
class TestConfirm extends FixtureTest {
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
			Assert.isTrue(alsoRanRound(m.id, runs("load", m.id)), "alone, every test of the mutant runs");
		}
		Assert.isTrue(confirmed >= 1);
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
	}

	/** Any test that fails in the second run confirms the kill, and `killedBy` is the test of the last run. **/
	function testAnotherTestOfTheClassConfirmsTheKill() {
		confirmWith("other:1");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.same(["LoadTest.testOther"], m.killedBy);
			Assert.equals(2, runs("load", m.id));
		}
	}

	/** A crash names no test: it is run again against the same tests, and alone when it doesn't happen again. **/
	function testACrashThatDoesNotHappenAgainIsCheckedAlone() {
		confirmWith("exit:1");
		Assert.equals(0, linesWith("more test").length, out.join("\n"));
		Assert.equals(mutants().length, linesWith("alone: Survived (was Killed)").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Survived", m.status);
			Assert.isNull(m.statusReason);
			Assert.equals(3, runs("load", m.id));
			Assert.isTrue(alsoRanRound(m.id, 2), "the same tests as before");
		}
	}

	function testACrashThatHappensAgainStands() {
		confirmWith("exit:1,2");
		Assert.equals(0, linesWith("alone").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.isNull(m.killedBy);
			Assert.equals("exit status 3, no test failed", m.statusReason);
			Assert.equals(2, runs("load", m.id));
		}
	}

	/** Alone it fails in the same test again: one more run, and that run decides. **/
	function testAKillAloneByAnUnreliableTestIsRunOnceMore() {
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

	/** The round names no test: a kill stands after one run. **/
	function testWithNoUnreliableTestAKillStandsAsItIs() {
		confirmWith("quiet:1,2,3");
		Assert.equals(0, linesWith("unreliable").length, out.join("\n"));
		for (m in mutants()) {
			Assert.equals("Killed", m.status);
			Assert.equals(1, runs("load", m.id));
		}
	}

	function testTheMoreLine() {
		Assert.equals("hxmutate: 1 more test is unreliable under load: media.FadeTest.testFadeOut", Load.moreLine("media.FadeTest.testFadeOut"));
	}

	/** A crash that didn't happen again is checked alone, and so isn't saved before it is. **/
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
		function killed(id:String):MutantResult
			return {
				id: id,
				file: "f.hx",
				mutatorName: "M",
				replacement: "r",
				location: {start: {line: 1, column: 1}, end: {line: 1, column: 2}},
				status: "Killed"
			};
		Assert.isTrue(Load.suspect(load, killed("x")));
		Assert.isFalse(Load.suspect(load, killed("y")));
	}

	/** The class of the test, whole whatever `testSelection` is, with the classes it depends on, and only the tests `tests` picks. **/
	function testTheChoiceOfOneClass() {
		function selected(tests:String):Selected
			return {
				choices: new Map(),
				observed: {
					tests: [
						{name: "a.A.one", seconds: 1, ids: []},
						{name: "a.A.two", seconds: 2, ids: []},
						{name: "B.b", seconds: 4, ids: []},
						{name: "C.c", seconds: 8, ids: []}
					],
					outside: [],
					depends: ["a.A" => ["B"]],
					baselineSeconds: 20
				},
				cfg: hxmutate.runner.Config.parse('{"hxml": "test.hxml", "testSelection": "method"$tests}')
			};
		var c = Selection.classOnly("a.A.two", selected(""));
		Assert.isFalse(c.all);
		Assert.same(["a.A.*", "B.*"], c.patterns);
		Assert.floatEquals(7, c.seconds);
		Assert.same(["a.A.two", "B.b"], Selection.classOnly("a.A.two", selected(', "tests": ["*", "!*.one"]')).patterns);
	}

	/** Runs the fixture with 2 workers; `mode` says which of each mutant's runs fail. **/
	function confirmWith(mode:String):Void {
		if (FileSystem.exists(OUT))
			for (f in FileSystem.readDirectory(OUT))
				FileSystem.deleteFile(OUT + "/" + f);
		else
			FileSystem.createDirectory(OUT);
		File.saveContent(OUT + "/mode", mode);
		out = [];
		err = [];
		Assert.equals(0, Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: 2}), err.join("\n"));
		Assert.isTrue(mutants().length >= 2);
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

	/** Whether run `k` of `LoadTest` with mutant `id` ran `RoundTest` too: both marks have the program's stamp. **/
	function alsoRanRound(id:String, k:Int):Bool {
		var stamp = File.getContent('$OUT/load-$id-$k');
		return [for (f in FileSystem.readDirectory(OUT)) if (f.startsWith('round-$id-') && File.getContent('$OUT/$f') == stamp) f].length == 1;
	}

	function linesWith(text:String):Array<String> {
		return [for (l in out) if (l.indexOf(text) >= 0) l];
	}
}
