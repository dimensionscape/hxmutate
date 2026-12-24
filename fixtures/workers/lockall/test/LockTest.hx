import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/**
	Passes alone and fails when another copy of the tests runs at the same time: the lock file is
	not named with `HXMUTATE_WORKER`, so two runs at once find it held, or lose it.
**/
class LockTest extends utest.Test {
	function testOneAtATime() {
		var lock = "out/lock.txt";
		if (FileSystem.exists(lock)) {
			Assert.fail("another run holds the lock");
			return;
		}
		File.saveContent(lock, "held");
		// With no mutant it is held long enough that runs started some seconds apart on a busy machine still overlap.
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		Sys.sleep(active == null || active == "" || active == "none" ? 10.0 : 0.3);
		FileSystem.deleteFile(lock);
		Assert.isTrue(Size.small(1));
		Assert.isTrue(Size.big(20));
	}

	function testBoth() {
		Assert.isFalse(Size.both(true, false));
		Assert.isTrue(Size.both(true, true));
	}
}
