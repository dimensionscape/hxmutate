class TestMain {
	static function main() {
		utest.UTest.run([new ChildTest(), new ParentTest()]);
	}
}
