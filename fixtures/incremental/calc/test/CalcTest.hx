import utest.Assert;

class CalcTest extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}

	function testScaled() {
		Assert.equals(7, Calc.scaled(3));
	}
}
