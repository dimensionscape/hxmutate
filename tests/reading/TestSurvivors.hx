package reading;

import hxmutate.Manifest.ManifestEntry;
import hxmutate.runner.CoverageFile.CoverageData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Survivors;
import sys.io.File;
import utest.Assert;

/** `survivors.txt`: its text (`reading.md`, "The survivors list"), and the fixtures it comes from. **/
class TestSurvivors extends FixtureTest {
	/** Calc.hx: line 13 is `x > 0` at column 7, line 36 is `return true;` with `true` at column 10. **/
	static final SOURCE = [for (i in 1...37) if (i == 13) "      x > 0" else if (i == 36) "  return true;" else ""].join("\n");

	static function entry(id:String, index:Int, line:Int, col:Int, end:Int, mutator:String, replacement:String, fn:String):ManifestEntry {
		return {
			id: id,
			index: index,
			key: 'src/Calc.hx|0|0|$mutator|$index',
			file: "src/Calc.hx",
			mutatorName: mutator,
			replacement: replacement,
			location: {start: {line: line, column: col}, end: {line: line, column: end}},
			excluded: false,
			fn: {name: fn, first: 1, last: 40}
		};
	}

	static function result(e:ManifestEntry, status:String):MutantResult {
		return {
			id: e.id,
			file: e.file,
			mutatorName: e.mutatorName,
			replacement: e.replacement,
			location: e.location,
			status: status
		};
	}

	static final survived = entry("6f1d09c2a4be", 0, 13, 7, 12, "EqualityOperator", "x >= 0", "Calc.sign");
	static final killed = entry("aaaaaaaaaaaa", 1, 13, 7, 12, "EqualityOperator", "x < 0", "Calc.sign");
	static final noCoverage = entry("91c4e07d55a0", 2, 36, 10, 14, "BooleanLiteral", "false", "Calc.flag");

	function testTextAsTheIntentShowsIt() {
		var mutants = [survived, killed, noCoverage];
		var results = [result(survived, "Survived"), result(killed, "Killed"), result(noCoverage, "NoCoverage")];
		var coverage:CoverageData = {outside: [], tests: [{name: "CalcTest.testSign", seconds: 0.1, marks: [0, 1]}]};
		Assert.equals("src/Calc.hx\n"
			+ "  Calc.sign\n"
			+ "    Survived   6f1d09c2a4be 13:7 EqualityOperator x > 0 -> x >= 0   tests: CalcTest\n"
			+ "  Calc.flag\n"
			+ "    NoCoverage 91c4e07d55a0 36:10 BooleanLiteral true -> false\n"
			+ "2 mutants to look at in 1 file\n",
			Survivors.text(results, mutants, ["src/Calc.hx" => SOURCE], coverage));
	}

	function testNoTestsPartWithoutPerTestData() {
		Assert.equals("src/Calc.hx\n"
			+ "  Calc.sign\n"
			+ "    Survived   6f1d09c2a4be 13:7 EqualityOperator x > 0 -> x >= 0\n"
			+ "1 mutant to look at in 1 file\n",
			Survivors.text([result(survived, "Survived")], [survived], ["src/Calc.hx" => SOURCE], null));
	}

	function testZeroWhenNothingSurvived() {
		Assert.equals("0 mutants to look at\n", Survivors.text([result(survived, "Killed"), result(killed, "CompileError")], [survived, killed], ["src/Calc.hx" => SOURCE], null));
		Assert.equals("0 mutants to look at\n", Survivors.text([], [], [], null));
	}

	function testClassesOfTheTestsThatReachTheMutant() {
		var coverage:CoverageData = {
			outside: [],
			tests: [
				{name: "pkg.ZedTest.testB", seconds: 0.1, marks: [0]},
				{name: "pkg.AlphaTest.testA", seconds: 0.1, marks: [0]},
				{name: "pkg.AlphaTest.testC", seconds: 0.1, marks: [0]},
				{name: "other.Nope.testD", seconds: 0.1, marks: [1]}
			]
		};
		Assert.equals("src/Calc.hx\n"
			+ "  Calc.sign\n"
			+ "    Survived   6f1d09c2a4be 13:7 EqualityOperator x > 0 -> x >= 0   tests: pkg.AlphaTest, pkg.ZedTest\n"
			+ "1 mutant to look at in 1 file\n",
			Survivors.text([result(survived, "Survived")], [survived], ["src/Calc.hx" => SOURCE], coverage));
	}

	function testTheFixtureWithSurvivorsAndNoCoverage() {
		Assert.equals(0, run("reading/survivors"));
		Assert.equals(File.getContent("fixtures/reading/survivors/expected.txt"), File.getContent("fixtures/reading/survivors/reports/survivors.txt"));
	}

	function testTheFixtureWhereEverythingIsKilled() {
		Assert.equals(0, run("reading/killed"));
		Assert.equals(File.getContent("fixtures/reading/killed/expected.txt"), File.getContent("fixtures/reading/killed/reports/survivors.txt"));
	}
}
