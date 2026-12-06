import utest.Assert;

class GateTest extends utest.Test {
	function testOpen() {
		Assert.isTrue(Gate.isOpen(3));
		Assert.isFalse(Gate.isOpen(2));
	}
}
