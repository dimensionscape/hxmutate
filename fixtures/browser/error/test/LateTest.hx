import utest.Assert;

class LateTest extends utest.Test {
	/** The check runs in a timer's callback, where utest does not catch what it throws. **/
	function testLater(async:utest.Async) {
		haxe.Timer.delay(() -> {
			Late.check(2);
			Assert.pass();
			async.done();
		}, 5);
	}
}
