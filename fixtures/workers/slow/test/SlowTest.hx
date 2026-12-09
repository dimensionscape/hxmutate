import utest.Assert;

/**
	Stands in for a machine so busy that a run takes far too long. Real load can't be made slow
	reliably, so a mutant's run on any worker but the first sleeps past its limit. A run with the
	machine to itself is on worker 1 and is quick. Nothing here kills a mutant.
**/
class SlowTest extends utest.Test {
	function testSizes() {
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		var worker = Sys.getEnv("HXMUTATE_WORKER");
		if (active != null && active != "" && active != "none" && worker != "1")
			Sys.sleep(8);
		Assert.isFalse(Size.both(false, false));
		Size.same(2, 2);
	}
}
