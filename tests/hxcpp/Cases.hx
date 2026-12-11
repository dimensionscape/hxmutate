package hxcpp;

/** The test classes of this area: add new ones here. **/
class Cases {
	public static function all():Array<utest.ITest> {
		return [new TestCppErrors(), new TestCppPlan(), new TestCppHang(), new TestCppRuns()];
	}
}
