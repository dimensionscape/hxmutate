class TestMain {
	static function main() {
		utest.UTest.run(([new PartTest(), new OtherTest(), new OneTest(), new AfterTest()] : Array<utest.ITest>));
	}
}
