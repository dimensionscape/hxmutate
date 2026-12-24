import utest.Assert;

/** Takes no time, and never ends with a mutant active. It runs before `SlowTest`. **/
class QuickTest extends utest.Test {
	function testQuick() {
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		if (active != null && active != "" && active != "none")
			Sys.sleep(60);
		Assert.isFalse(Size.both(false, false));
	}
}
