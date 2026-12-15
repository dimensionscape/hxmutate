class TestMain {
	static function main() {
		utest.UTest.run([new CalcTest(), new UtilTest(), new GateTest()]);
	}

	/** Never called: it makes the build compile `Spare`, which no test reaches. **/
	@:keep static function spare():Int {
		return Spare.next(0);
	}
}
