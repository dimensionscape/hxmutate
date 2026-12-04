class TestAll {
	static function main() {
		utest.UTest.run([
			new TestGlob(),
			new TestConfig(),
			new TestReport(),
			new TestCompilerErrors(),
			new TestRunner()
		]);
	}
}
