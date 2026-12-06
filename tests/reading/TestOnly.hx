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
		Assert.isFalse(FileSystem.exists("fixtures/reading/survivors/.hxmutate"));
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
}
