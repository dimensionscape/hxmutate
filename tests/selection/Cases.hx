package selection;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestPatterns(), new TestChoose(), new TestAdapter(), new TestRuns(), new TestBothWays(), new TestChosenTests(), new TestProgram()];
	}
}
