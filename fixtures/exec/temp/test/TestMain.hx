import utest.Assert;

class TestMain extends utest.Test {
	static function main() {
		utest.UTest.run([new TestMain()]);
	}

	function testSign() {
		Assert.equals(1, Calc.sign(5));
		Assert.equals(-1, Calc.sign(-5));
		Assert.equals(0, Calc.sign(0));
	}

	/** Misses the bounds: `>=` against `>` survives. **/
	function testRange() {
		Assert.isTrue(Calc.inRange(5, 1, 10));
		Assert.isFalse(Calc.inRange(50, 1, 10));
	}

	function testEdge() {
		Assert.isTrue(Calc.isEdge(1, 1, 9));
		Assert.isFalse(Calc.isEdge(5, 1, 9));
	}

	function testParity() {
		Assert.equals("even", Calc.parity(4));
		Assert.equals("odd", Calc.parity(3));
	}

	function testFlag() {
		Assert.isTrue(Calc.flag(true));
	}
}
