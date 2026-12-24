package build;

import hxmutate.Reads;
import utest.Assert;

/**
	The files a build read, as the compiler wrote them down and as the next run looks at them (`Kept`). The compiler
	gives a file's time with its fraction of a second and Neko without: both must come to the same time, or a file with
	no hash (the standard library's) never matches and the build is made on every run.
**/
class TestReads extends utest.Test {
	function testAFilesTimeIsTheSameInTheCompilerAndHere() {
		var there = StampedInMacro.stamps("src/hxmutate/runner");
		Assert.isTrue(there.length > 10);
		for (r in there) {
			Assert.equals(r.m, Reads.stamp(r.f).m, r.f);
			Assert.isTrue(Reads.same(r), r.f);
		}
	}

	/** An edit of the same size, less than a second after the compiler read the file. **/
	function testAnEditInTheSameSecondIsSeen() {
		Assert.same([true, false], StampedInMacro.editedAtOnce());
	}
}
