class TestMain {
	/** `Calc.stopIfZero` runs before the tests: code outside any test. (utest exits the process when it ends.) **/
	static function main() {
		Calc.stopIfZero(0);
		utest.UTest.run([new CalcTest()]);
	}
}
