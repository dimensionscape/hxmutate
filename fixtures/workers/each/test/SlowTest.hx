import utest.Assert;

/** Takes two seconds, always. It kills no mutant. **/
class SlowTest extends utest.Test {
	function testSlow() {
		Sys.sleep(2);
		Size.both(false, false);
		Size.same(2, 2);
		Assert.pass();
	}
}
