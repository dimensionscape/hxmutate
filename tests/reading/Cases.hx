package reading;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestSurvivors(), new TestOnly(), new TestIgnore(), new TestLines()];
	}
}
