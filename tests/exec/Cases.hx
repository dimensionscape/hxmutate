package exec;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestExec(), new TestStop(), new TestSweep(), new TestTemp(), new TestWatchdog()];
	}
}
