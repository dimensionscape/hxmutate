import utest.Assert;

class Main extends utest.Test {
	static function main() {
		utest.UTest.run([new Main()]);
	}

	function testSame() {
		Assert.isTrue(Calc.sameSide(1, 1));
		Assert.isFalse(Calc.sameSide(1, 2));
	}
}
