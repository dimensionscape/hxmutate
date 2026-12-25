package workers;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestWorkers(), new TestLoad(), new TestConfirm(), new TestEachTest(), new TestAside()];
	}
}
