import utest.Assert;

class TestMain extends utest.Test {
	static function main() {
		utest.UTest.run([new TestMain()]);
	}

	function testUpTo() {
		Assert.equals(3, Count.upTo(3));
	}
}
