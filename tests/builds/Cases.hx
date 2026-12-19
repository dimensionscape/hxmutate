package builds;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestBuilds(), new TestBuildsConfig(), new TestBuildsRun(), new TestBuildsMemory(), new TestBuildsKept()];
	}
}
