import utest.Assert;

class CalcTest extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}

	function testBoth() {
		Assert.isTrue(Calc.bothOn(true, true));
		Assert.isFalse(Calc.bothOn(true, false));
	}
}
