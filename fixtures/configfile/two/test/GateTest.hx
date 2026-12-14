import utest.Assert;

class GateTest extends utest.Test {
	function testOpen() {
		Assert.isTrue(Gate.open(3, false));
		Assert.isFalse(Gate.open(3, true));
	}

	/** Weak on purpose: some mutants survive. **/
	function testSide() {
		Assert.isTrue(Gate.sameSide(1, 1));
	}
}
