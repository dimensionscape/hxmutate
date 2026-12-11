import utest.Assert;

class Main extends utest.Test {
	static function main() {
		utest.UTest.run([new Main()]);
	}

	function testAdult() {
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}
}
