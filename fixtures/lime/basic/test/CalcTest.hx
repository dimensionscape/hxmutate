import utest.Assert;

class CalcTest extends utest.Test {
	function testClamp() {
		Assert.equals(5, Calc.clamp(5, 0, 10));
		Assert.equals(0, Calc.clamp(-3, 0, 10));
		Assert.equals(10, Calc.clamp(30, 0, 10));
	}

	function testIsEven() {
		Assert.isTrue(Calc.isEven(4));
		Assert.isFalse(Calc.isEven(7));
	}
}
