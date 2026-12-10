import utest.Assert;

class CalcTest extends utest.Test {
	function setupClass() {
		Log.add("CalcTest");
	}

	function testAdult() {
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}

	function testBoth() {
		Assert.isTrue(Calc.both(true, true));
	}

	function testJs() {
		Assert.isTrue(Calc.isJs());
	}

	function testCount() {
		Assert.equals(3, Calc.count(3));
	}
}
