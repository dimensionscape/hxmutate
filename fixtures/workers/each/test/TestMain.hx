class TestMain {
	static function main() {
		utest.UTest.run(([new QuickTest(), new SlowTest()] : Array<utest.ITest>));
	}
}
