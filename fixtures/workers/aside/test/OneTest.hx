import utest.Assert;

/** The one test of a class that another depends on. **/
class OneTest extends utest.Test {
	function testOne()
		Assert.isTrue(Script.step("One"));
}
