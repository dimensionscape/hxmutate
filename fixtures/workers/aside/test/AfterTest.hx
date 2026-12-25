import utest.Assert;

/** Never runs without `OneTest`. **/
@:depends(OneTest)
class AfterTest extends utest.Test {
	function testAfter()
		Assert.isTrue(Script.step("After"));
}
