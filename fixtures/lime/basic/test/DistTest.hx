import utest.Assert;

class DistTest extends utest.Test {
	function testShorter() {
		Assert.isTrue(Dist.shorter(1, 2));
		Assert.isFalse(Dist.shorter(2, 1));
	}

	function testSame() {
		Assert.isTrue(Dist.same(3, 3));
		Assert.isFalse(Dist.same(3, 4));
	}
}
