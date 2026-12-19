import utest.Assert;

class Main extends utest.Test {
	static function main() {
		utest.UTest.run([new Main()]);
	}

	function testAdult() {
		// A file the test asks for: with it the baseline fails, and the build is the same.
		Assert.isFalse(sys.FileSystem.exists("fail.txt"));
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}
}
