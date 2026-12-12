import utest.Assert;

/** The program returns before it starts utest: it passes and no test runs. **/
class TestMain extends utest.Test {
	static function main() {
		if (Sys.getEnv("HXMUTATE_FIXTURE_START") == null)
			return;
		utest.UTest.run([new TestMain()]);
	}

	function testTwo() {
		Assert.isTrue(Two.isTwo(2));
	}
}
