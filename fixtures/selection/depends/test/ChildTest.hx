import utest.Assert;

@:depends(ParentTest)
class ChildTest extends utest.Test {
	function testBig() {
		Assert.isTrue(Child.big(101));
	}
}
