import utest.Assert;

/** Four tests that always run in this order. **/
class PartTest extends utest.Test {
	function testA()
		Assert.isTrue(Script.step("A"));

	@:depends(testA)
	function testB()
		Assert.isTrue(Script.step("B"));

	@:depends(testB)
	function testC()
		Assert.isTrue(Script.step("C"));

	@:depends(testC)
	function testD()
		Assert.isTrue(Script.step("D"));
}
