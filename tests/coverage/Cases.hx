package coverage;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestCoverageFile(), new TestAnalysis(), new TestThreads(), new TestInit()];
	}
}
