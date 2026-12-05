package util;

import hxmutate.Glob;
import hxmutate.Paths;
import utest.Assert;

class TestGlob extends utest.Test {
	function testDoubleStarMatchesAnyDepth() {
		Assert.isTrue(Glob.matches("src/**/*.hx", "src/A.hx"));
		Assert.isTrue(Glob.matches("src/**/*.hx", "src/a/b/C.hx"));
		Assert.isFalse(Glob.matches("src/**/*.hx", "test/A.hx"));
		Assert.isFalse(Glob.matches("src/**/*.hx", "src/A.hxml"));
	}

	function testSingleStarStaysInOneFolder() {
		Assert.isTrue(Glob.matches("src/*.hx", "src/A.hx"));
		Assert.isFalse(Glob.matches("src/*.hx", "src/a/B.hx"));
	}

	function testExactAndSpecialCharacters() {
		Assert.isTrue(Glob.matches("src/Dist.hx", "src/Dist.hx"));
		Assert.isFalse(Glob.matches("src/Dist.hx", "src/DistXhx"));
		Assert.isTrue(Glob.matches("src/a+b/?.hx", "src/a+b/C.hx"));
		Assert.isTrue(Glob.matches("src/**/*.hx", "src\\a\\C.hx"));
	}

	function testRelative() {
		Assert.equals("src/A.hx", Paths.relative("C:/p", "C:/p/src/A.hx"));
		Assert.isNull(Paths.relative("C:/p", "C:/pq/src/A.hx"));
		Assert.isNull(Paths.relative("C:/p", "C:/lib/src/A.hx"));
	}
}
