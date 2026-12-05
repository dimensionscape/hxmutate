import utest.Assert;

class TestMain extends utest.Test {
	static function main() {
		utest.UTest.run([new TestMain()]);
	}

	function testEven() {
		Assert.isTrue(Parity.isEven(4));
		Assert.isFalse(Parity.isEven(3));
	}
}
