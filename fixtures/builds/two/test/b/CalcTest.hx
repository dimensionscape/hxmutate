import utest.Assert;

/** Build b: checks the limit of isAdult, and isNegative, which only this build compiles. **/
class CalcTest extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}

	function testSame() {
		Assert.isFalse(Calc.sameSide(1, 2));
	}

	function testNegative() {
		Assert.isTrue(Calc.isNegative(-1));
		Assert.isFalse(Calc.isNegative(1));
	}
}
