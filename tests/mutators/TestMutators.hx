package mutators;

import hxmutate.runner.Runner;
import utest.Assert;

/**
	One test per mutator: its fixture folder in `fixtures/mutators/` holds a small project and the
	mutants it should give. Add a mutator by adding a fixture folder and a method here.
**/
class TestMutators extends FixtureTest {
	/** `--list` over the fixture: one type-check and a text comparison, no test run. **/
	function check(mutator:String) {
		out = [];
		err = [];
		Assert.equals(0, Runner.run("fixtures/mutators/" + mutator, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {list: true}));
		Assert.same(Expect.withoutStatus(Expect.expected(mutator)), Expect.listed(out));
	}

	function testArithmeticOperator() {
		check("ArithmeticOperator");
	}

	function testUnaryOperator() {
		check("UnaryOperator");
	}

	function testUpdateOperator() {
		check("UpdateOperator");
	}

	function testAssignmentOperator() {
		check("AssignmentOperator");
	}

	/** `mutator.excludedMutations` leaves UnaryOperator out: its lines are not in the list. **/
	function testExcludedMutationsAreLeftOut() {
		check("ExcludedMutations");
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

	function testBlockStatement() {
		check("BlockStatement");
	}
}
