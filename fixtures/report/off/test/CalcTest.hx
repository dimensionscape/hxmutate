import utest.Assert;

class CalcTest extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(19));
		Assert.isFalse(Calc.isAdult(18));
	}

	function testChild() {
		Assert.isFalse(Calc.isAdult(10));
	}
}
