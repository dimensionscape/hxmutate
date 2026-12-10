import utest.Assert;

class BufferTest extends utest.Test {
	function testBefore() {
		Assert.isTrue(Buffer.before(3, 4));
		Assert.isFalse(Buffer.before(4, 3));
		Assert.isFalse(Buffer.before(3, 3));
	}

	function testEmpty() {
		Assert.isTrue(Buffer.isEmpty(0));
		Assert.isFalse(Buffer.isEmpty(2));
	}
}
