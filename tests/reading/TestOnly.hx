package reading;

import hxmutate.runner.Cli;
import hxmutate.runner.Runner;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/** `--only ID`: the option, and the exit status and progress lines of a run over named mutants (`reading.md`, "Testing one mutant again"). **/
class TestOnly extends FixtureTest {
	function start() {
		out = [];
		err = [];
	}

	/** `haxelib run hxmutate --only ID ...` over `fixtures/FIXTURE`. **/
	function only(fixture:String, ids:Array<String>):Int {
		start();
		var status = Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {only: ids});
		// These projects have no test framework: perTest says so once, before the mutants (F2).
		out.remove('hxmutate: no test framework found: coverageAnalysis is "all"');
		out.remove('hxmutate: building the tests');
		out.remove('hxmutate: using the last build: nothing it was made from has changed');
		out.remove('hxmutate: running the tests without mutants');
		return status;
	}

	/** The ids `--list` gives for `fixtures/FIXTURE`. **/
	function idsOf(fixture:String):Array<String> {
		start();
		Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {list: true});
		return [for (i in 0...out.length - 1) out[i].substr(0, 12)];
	}

	function testParse() {
		var o = Cli.parse(["--only", "6f1d09c2a4be", "--only", "47b717c18a5d"]);
		Assert.same(["6f1d09c2a4be", "47b717c18a5d"], o.only);
		Assert.isNull(o.error);
	}

	function testParseErrors() {
		Assert.stringContains("--only needs a mutant id", Cli.parse(["--only"]).error);
		Assert.stringContains("--only needs a mutant id", Cli.parse(["--only", "--list"]).error);
	}

	function testUnknownIdIsExitTwo() {
		Assert.equals(2, only("reading/survivors", ["000000000000"]));
		Assert.same(["hxmutate: error: no mutant has the id 000000000000: after an edit a mutant's id may have changed; list them again with --list"], err);
		Assert.equals(0, out.length);
	}

	function testOneSurvivorIsExitOneAndWritesNoReport() {
		var report = "fixtures/reading/survivors/reports/";
		for (f in ["mutation.json", "survivors.txt"])
			if (FileSystem.exists(report + f))
				FileSystem.deleteFile(report + f);
		Assert.equals(1, only("reading/survivors", ["47b717c18a5d"]));
		Assert.same(["[1/1] Survived EqualityOperator src/Calc.hx:3 x >= 0"], out);
		Assert.isFalse(FileSystem.exists(report + "mutation.json"));
		Assert.isFalse(FileSystem.exists(report + "survivors.txt"));
		Assert.isTrue(Left.nothing("fixtures/reading/survivors/.hxmutate"));
	}

	function testAMutantNoTestReachesIsExitOne() {
		Assert.equals(1, only("reading/survivors", ["921a4af056a5"]));
		Assert.same(["NoCoverage BooleanLiteral src/Calc.hx:11 false"], out);
	}

	function testSeveralNamedMutants() {
		Assert.equals(1, only("reading/survivors", ["47b717c18a5d", "13cb2f2d2ea1", "921a4af056a5"]));
		Assert.equals(3, out.length);
	}

	function testEveryNamedMutantKilledIsExitZero() {
		var ids = idsOf("reading/killed");
		Assert.isTrue(ids.length > 0);
		Assert.equals(0, only("reading/killed", ids));
		Assert.equals(ids.length, out.length);
		for (line in out)
			Assert.stringContains(" Killed ", line);
	}

	// --- builds (`reading.md`, "Testing one mutant again": with `builds`, every build that compiles the mutant tests it)

	/** The ids of `--list` with the line `LINE` of `src/FILE` in their text. **/
	function idsAt(fixture:String, file:String, line:Int):Array<String> {
		start();
		Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {list: true});
		return [for (l in out) if (l.indexOf(file + ":" + line + ":") > 0 && ~/^[0-9a-f]{12} /.match(l)) l.substr(0, 12)];
	}

	/** A mutant both builds compile and both kill is run in both, with a line for each; it is `Killed`, so the exit status is 0. **/
	function testEachBuildThatCompilesTheMutantRunsIt() {
		// Calc.isAdult has `age >= 18`, on line 3: the replacement `false` is killed by the tests of a and of b.
		var ids = idsAt("reading/onlybuilds", "src/Calc.hx", 3).filter(id -> true);
		Assert.isTrue(ids.length > 0);
		var killedBoth = null;
		for (id in ids) {
			var status = only("reading/onlybuilds", [id]);
			var a = [for (l in out) if (l.startsWith("a: ")) l], b = [for (l in out) if (l.startsWith("b: ")) l];
			Assert.equals(1, a.length, out.join("\n"));
			Assert.equals(1, b.length, out.join("\n"));
			if (a[0].indexOf(" Killed ") > 0 && b[0].indexOf(" Killed ") > 0) {
				killedBoth = id;
				Assert.equals(0, status);
			}
		}
		Assert.notNull(killedBoth, "a mutant killed in both builds");
	}

	/** The status is the one the builds give together: killed by one of them is `Killed`, even where the other build lets it survive. **/
	function testTheExitStatusIsTheCombinedStatus() {
		var survivesInA = null;
		for (id in idsAt("reading/onlybuilds", "src/Calc.hx", 3)) {
			only("reading/onlybuilds", [id]);
			var a = [for (l in out) if (l.startsWith("a: ")) l][0], b = [for (l in out) if (l.startsWith("b: ")) l][0];
			if (a.indexOf(" Survived ") > 0 && b.indexOf(" Killed ") > 0) {
				survivesInA = id;
				Assert.equals(0, only("reading/onlybuilds", [id]), "Killed in b is Killed");
			}
		}
		Assert.notNull(survivesInA, "a mutant that survives in a and is killed in b");
		// Gate is not in build a: only b runs it.
		var gate = idsAt("reading/onlybuilds", "src/Gate.hx", 4);
		Assert.isTrue(gate.length > 0);
		only("reading/onlybuilds", [gate[0]]);
		Assert.equals(0, [for (l in out) if (l.startsWith("a: ")) l].length, out.join("\n"));
		Assert.equals(1, [for (l in out) if (l.startsWith("b: ")) l].length, out.join("\n"));
	}

	/** Every build runs its baseline first: a test that doesn't compile in one build stops the run with that build's error. **/
	function testATestThatOnlyCompilesInOneBuildStopsTheRun() {
		Assert.equals(2, only("reading/onlybreak", ["000000000000"]));
		Assert.isTrue(err.length > 0);
		Assert.stringContains("isNegative", err.join("\n"));
		Assert.stringContains("a", err.join("\n").split("\n")[0]);
		Assert.equals(0, [for (l in out) if (l.indexOf("] ") > 0 && l.indexOf("[") >= 0) l].length, "no mutant ran");
	}
}
