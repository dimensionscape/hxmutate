package mutators;

import utest.Assert;

/**
	One test per mutator: its fixture folder in `fixtures/mutators/` holds a small project and the
	mutants it should give. Add a mutator by adding a fixture folder and a method here.
**/
class TestMutators extends FixtureTest {
	function check(mutator:String) {
		Assert.equals(0, run("mutators/" + mutator));
		Assert.same(Expect.expected(mutator), Expect.lines(report("mutators/" + mutator)));
	}

	function testEqualityOperator() {
		check("EqualityOperator");
	}

	function testLogicalOperator() {
		check("LogicalOperator");
	}

	function testConditionalExpression() {
		check("ConditionalExpression");
	}

	function testBooleanLiteral() {
		check("BooleanLiteral");
	}
}
