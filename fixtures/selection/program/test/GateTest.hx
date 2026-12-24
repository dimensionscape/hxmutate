import utest.Assert;

class GateTest extends utest.Test {
	/** Weak on purpose: `>=` and `<=` survive. **/
	function testOpen() {
		Assert.isTrue(Gate.isOpen(3));
		Assert.isFalse(Gate.isOpen(1));
		Assert.isTrue(Gate.isShut(1));
		Assert.isFalse(Gate.isShut(3));
	}

	function testSame() {
		Assert.isTrue(Gate.same(1, 1));
		Assert.isTrue(Gate.other(1, 2));
	}
}
