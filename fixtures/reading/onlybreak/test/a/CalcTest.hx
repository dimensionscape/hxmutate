import utest.Assert;

/** Build a: checks ages away from the limit, so the boundary mutant of isAdult survives here. **/
class CalcTest extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(30));
		Assert.isFalse(Calc.isAdult(5));
	}

	function testSenior() {
		Assert.isTrue(Calc.isSenior(70));
		Assert.isFalse(Calc.isSenior(20));
	}

	function testSame() {
		Assert.isTrue(Calc.sameSide(1, 1));
	}

	/** Build a doesn't compile isNegative: this test is written for build b. **/
	function testNegative() {
		Assert.isTrue(Calc.isNegative(-1));
	}
}
