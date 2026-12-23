package lime;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestCommands(), new TestLimeKept(), new TestLimeRoute()];
	}
}
