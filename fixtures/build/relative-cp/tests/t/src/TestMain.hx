import utest.Assert;
class TestMain extends utest.Test {
	static function main() utest.UTest.run([new TestMain()]);
	function testCheck() {
		Assert.isTrue(Calc.check("a"));
		Assert.isFalse(Calc.check(""));
	}
}
