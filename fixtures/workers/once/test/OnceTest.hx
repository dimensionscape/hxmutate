import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/**
	A run with a mutant leaves `out/ran-ID-K` for its Kth run, and hangs when it is the first, or when
	`out/always` is there: a mutant that never ends. Nothing here kills a mutant.
**/
class OnceTest extends utest.Test {
	function testSizes() {
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		if (active != null && active != "" && active != "none") {
			var k = 1;
			while (FileSystem.exists('out/ran-$active-$k'))
				k++;
			File.saveContent('out/ran-$active-$k', "");
			if (k == 1 || FileSystem.exists("out/always"))
				Sys.sleep(30);
		}
		Assert.isFalse(Size.both(false, false));
		Size.same(2, 2);
	}
}
