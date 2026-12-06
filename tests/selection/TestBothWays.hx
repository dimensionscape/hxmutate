package selection;

import utest.Assert;

/**
	The check the design asks for (`design.md`, section 6): every fixture is run twice, with the tests
	each mutant is reached by (`perTest`, by class and, where there are tests to tell apart, by method)
	and with every test (`coverageAnalysis` "off"), and the statuses must be the same. A mutant that one
	run kills and the other does not means the selection left out a test it needed, or ran one it should not have.
	The one difference allowed: a mutant no test reaches is `NoCoverage` selected and `Survived` with every test.
**/
class TestBothWays extends FixtureTest {
	/** The fixtures, and whether a run by method tells something the run by class doesn't. **/
	static var fixtures = [
		{name: "selection/classes", method: true},
		{name: "selection/nothing", method: false},
		{name: "selection/depends", method: true},
		{name: "runner/utest", method: false},
		{name: "mutators/BooleanLiteral", method: false},
		{name: "mutators/ConditionalExpression", method: false},
		{name: "mutators/EqualityOperator", method: false},
		{name: "mutators/LogicalOperator", method: false}
	];

	function statusesOf(fixture:String, name:String, settings:Dynamic):Map<String, String> {
		var variant = Variant.make(fixture, name, settings);
		run(variant);
		return Variant.statuses(report(variant));
	}

	function compare(fixture:String, all:Map<String, String>, selected:Map<String, String>, how:String) {
		Assert.isTrue(Lambda.count(all) > 0, fixture + " has mutants");
		Assert.equals(Lambda.count(all), Lambda.count(selected), fixture);
		for (id => status in all) {
			var got = selected.get(id);
			Assert.isTrue(got == status || (got == "NoCoverage" && status == "Survived"), '$fixture: mutant $id is $status with every test, $got selected $how');
		}
	}

	function testEveryFixtureGivesTheSameStatusesWithSelectedTestsAndWithEveryTest() {
		for (f in fixtures) {
			var name = StringTools.replace(f.name, "/", "-");
			var all = statusesOf(f.name, name + "-all", {coverageAnalysis: "off"});
			compare(f.name, all, statusesOf(f.name, name + "-class", {testSelection: "class"}), "by class");
			if (f.method)
				compare(f.name, all, statusesOf(f.name, name + "-method", {testSelection: "method"}), "by method");
		}
	}
}
