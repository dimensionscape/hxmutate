import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/**
	Passes alone and fails when another copy of the tests runs at the same time: the lock file is
	not named with `HXMUTATE_WORKER`, so two runs at once find it held, or lose it. What it holds tells whose it is:
	of two runs that start in the same instant, one finds the other's number in it.
**/
class LockTest extends utest.Test {
	function testOneAtATime() {
		var lock = "out/lock.txt";
		if (FileSystem.exists(lock)) {
			Assert.fail("another run holds the lock");
			return;
		}
		var me = "held by " + Sys.getEnv("HXMUTATE_WORKER");
		File.saveContent(lock, me);
		// With no mutant it is held long enough that runs started some seconds apart on a busy machine still overlap.
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		Sys.sleep(active == null || active == "" || active == "none" ? 10.0 : 0.3);
		var held = try File.getContent(lock) catch (_:Dynamic) "nobody";
		if (held == me)
			FileSystem.deleteFile(lock);
		Assert.equals(me, held);
		Assert.isTrue(Size.small(1));
		Assert.isTrue(Size.big(20));
	}

	function testBoth() {
		Assert.isFalse(Size.both(true, false));
		Assert.isTrue(Size.both(true, true));
	}
}
