import utest.Assert;

class TestMain extends utest.Test {
	static function main() {
		utest.UTest.run([new TestMain()]);
	}

	function testFails() {
		Assert.isTrue(Parity.isEven(3));
	}
}
