class TestMain {
	static function main() {
		utest.UTest.run([new CalcTest(), new WordsTest(), new TableTest()]);
	}
}
