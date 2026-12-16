package reading;

import hxmutate.Manifest.ManifestEntry;
import hxmutate.runner.CoverageFile.CoverageData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Survivors;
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
		Assert.equals(readText("fixtures/reading/survivors/expected.txt"), readText("fixtures/reading/survivors/reports/survivors.txt"));
	}

	/** precision.md, "The code that was compiled": the mutant's text is the branch of `#if` that was compiled, not the directive lines. **/
	function testTheCompiledBranchIsShownNotTheDirectives() {
		Assert.equals(0, run("reading/directives"), err.join("\n"));
		Assert.equals(readText("fixtures/reading/directives/expected.txt"), readText("fixtures/reading/directives/reports/survivors.txt"));
		for (line in out)
			Assert.isFalse(line.indexOf("#") >= 0, line);
	}

	/** `reading.md`: a line ends with the `#if` condition its file, function or mutant is compiled under, and shows only what the line above doesn't. **/
	function testLinesEndWithTheirConditions() {
		Assert.equals(0, run("reading/conditions"), err.join("\n"));
		Assert.equals(readText("fixtures/reading/conditions/expected.txt"), readText("fixtures/reading/conditions/reports/survivors.txt"));
	}

	/** The parts of a run and their merge show the conditions the whole run does. **/
	function testPartsAndMergeShowTheSameConditions() {
		Assert.equals(0, run("reading/conditions"), err.join("\n"));
		var whole = readText("fixtures/reading/conditions/reports/survivors.txt").split("\n");
		var dir = "fixtures/reading/conditions/reports/";
		for (k in 1...3) {
			out = [];
			err = [];
			Assert.equals(0, hxmutate.runner.Runner.run("fixtures/reading/conditions", Sys.getCwd(), s -> out.push(s), s -> err.push(s), hxmutate.runner.Cli.parse(["--shard", '$k/2'])), err.join("\n"));
			var part = readText(dir + 'survivors-${k}of2.txt');
			for (l in part.split("\n"))
				if (l.indexOf("(only when") >= 0)
					Assert.isTrue(whole.indexOf(l) >= 0, l);
		}
		Assert.equals(0, hxmutate.runner.Merge.run("fixtures/reading/conditions", ["reports/mutation-1of2.json", "reports/mutation-2of2.json", "--out", "reports/merged"], s -> {}, s -> err.push(s)), err.join("\n"));
		var merged = readText(dir + "merged/survivors.txt").split("\n");
		whole.sort((p, q) -> p < q ? -1 : p > q ? 1 : 0);
		merged.sort((p, q) -> p < q ? -1 : p > q ? 1 : 0);
		Assert.same(whole, merged);
	}

	function testConditionsOfElseif() {
		var c = new hxmutate.runner.Conditions(["package;", "#if a", "x;", "#elseif b || c", "y;", "#elseif d", "z;", "#else", "w;", "#end"].join("\n"));
		Assert.equals("a", c.levels(null, 3).mutant);
		Assert.equals("!a && (b || c)", c.levels(null, 5).mutant);
		Assert.equals("!a && !(b || c) && d", c.levels(null, 7).mutant);
		Assert.equals("!a && !(b || c) && !d", c.levels(null, 9).mutant);
		Assert.isNull(c.levels(null, 1));
	}

	function testTheTextOfASourceWithDirectives() {
		var source = ["#if flash", "Std.isOfType", "#else", "Std.is", "#end", "(object, ByteArrayData)"].join("\n");
		var e = entry("6f1d09c2a4be", 0, 2, 1, 24, "EqualityOperator", "Std.is(object, ByteArrayData) != x", "Calc.sign");
		e.location.end = {line: 6, column: 24};
		e.original = "Std.is(object, ByteArrayData)";
		Assert.equals("src/Calc.hx\n"
			+ "  Calc.sign\n"
			+ "    Survived   6f1d09c2a4be 2:1 EqualityOperator Std.is(object, ByteArrayData) -> Std.is(object, ByteArrayData) != x\n"
			+ "1 mutant to look at in 1 file\n",
			Survivors.text([result(e, "Survived")], [e], ["src/Calc.hx" => source], null));
	}

	function testTheFixtureWhereEverythingIsKilled() {
		Assert.equals(0, run("reading/killed"));
		Assert.equals(readText("fixtures/reading/killed/expected.txt"), readText("fixtures/reading/killed/reports/survivors.txt"));
	}
}
