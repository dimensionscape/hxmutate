package report;

import hxmutate.runner.TestFiles;
import utest.Assert;

/**
	The report with `perTest` (`coverage.md`, "Tests in the report"), run over `fixtures/report/calc`:
	the tests, each mutant's `coveredBy` and `killedBy`, and a mutant killed by an exit with no failing
	test. `fixtures/report/off` is the same project with `coverageAnalysis` "off": no new field at all.
**/
class TestPerTest extends FixtureTest {
	function calcMutants(r:Dynamic):Array<Dynamic> {
		return Reflect.field(Reflect.field(r, "files"), "src/Calc.hx").mutants;
	}

	function withReplacement(r:Dynamic, text:String):Dynamic {
		for (m in calcMutants(r))
			if (m.replacement == text)
				return m;
		Assert.fail('no mutant replaces with $text');
		return null;
	}

	function testFileOfATest() {
		Assert.equals("math/Vector2Test.hx", TestFiles.fileOf("math.Vector2Test.testAdd"));
		Assert.equals("CalcTest.hx", TestFiles.fileOf("CalcTest.testAdult"));
	}

	function testTheTestsAreListedByFile() {
		Assert.equals(0, run("report/calc"));
		var r = report("report/calc");
		Assert.same(["CalcTest.hx"], Reflect.fields(Reflect.field(r, "testFiles")));
		var tests:Array<Dynamic> = Reflect.field(Reflect.field(r, "testFiles"), "CalcTest.hx").tests;
		Assert.same(["CalcTest.testAdult", "CalcTest.testChild"], [for (t in tests) t.id]);
		Assert.same(["CalcTest.testAdult", "CalcTest.testChild"], [for (t in tests) t.name]);
	}

	function testAMutantNamesWhoReachesItAndWhoKilledIt() {
		Assert.equals(0, run("report/calc"));
		var m = withReplacement(report("report/calc"), "age >= 18");
		Assert.equals("Killed", m.status);
		Assert.same(["CalcTest.testAdult", "CalcTest.testChild"], m.coveredBy);
		Assert.same(["CalcTest.testAdult"], m.killedBy);
		Assert.isFalse(Reflect.hasField(m, "statusReason"));
	}

	function testAKilledMutantWithNoFailingTestGivesTheExitStatus() {
		Assert.equals(0, run("report/calc"));
		var m = withReplacement(report("report/calc"), "n == 0");
		Assert.equals("Killed", m.status);
		Assert.same([], m.coveredBy);
		Assert.isFalse(Reflect.hasField(m, "killedBy"));
		Assert.equals("exit status 3, no test failed", m.statusReason);
	}

	function testWithoutPerTestTheReportIsAsItWas() {
		Assert.equals(0, run("report/off"));
		var r = report("report/off");
		Assert.isFalse(Reflect.hasField(r, "testFiles"));
		for (m in calcMutants(r)) {
			Assert.isFalse(Reflect.hasField(m, "coveredBy"));
			Assert.isFalse(Reflect.hasField(m, "killedBy"));
		}
		Assert.isFalse(Reflect.hasField(withReplacement(r, "n == 0"), "statusReason"));
	}
}
