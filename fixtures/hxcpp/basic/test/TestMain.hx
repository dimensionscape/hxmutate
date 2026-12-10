class TestMain {
	/** Keeps Spare in the build; the tests never call it. **/
	static function unused() {
		Spare.big(1);
	}

	static function main() {
		utest.UTest.run([new CalcTest(), new WordsTest()]);
	}
}
