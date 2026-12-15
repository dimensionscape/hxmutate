import utest.Assert;

class UtilTest extends utest.Test {
	function testTwice() {
		Assert.equals(6, Util.twice(3));
	}
}
