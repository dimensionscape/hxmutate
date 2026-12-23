class TestMain {
	static function main() {
		utest.UTest.run([new RoundTest(), new LoadTest()]);
	}
}
