package build;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestCompilerErrors(), new TestBuild(), new TestKept(), new TestReads()];
	}
}
