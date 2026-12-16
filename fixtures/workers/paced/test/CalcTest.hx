import utest.Assert;

class CalcTest extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}

	function testChild() {
		Assert.isFalse(Calc.isAdult(3));
	}

	/** Fails only when a test of hxmutate asks for it. **/
	function testAskedToFail() {
		Assert.notEquals("1", Sys.getEnv("HXMUTATE_FIXTURE_FAIL"));
	}

	function testBoth() {
		Assert.isTrue(Calc.bothOn(true, true));
		Assert.isFalse(Calc.bothOn(true, false));
	}
}
