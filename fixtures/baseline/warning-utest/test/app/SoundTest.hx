package app;

import utest.Assert;

/** Passes, with a warning: utest counts the warning and exits with status 1, though no test failed. **/
class SoundTest extends utest.Test {
	function testTwo() {
		Assert.isTrue(Two.isTwo(2));
		Assert.warn("no audio device here");
	}
}
