class TestMain {
	static function main() {
		utest.UTest.run([new app.FirstTest(), new app.FutureTest()]);
	}
}
