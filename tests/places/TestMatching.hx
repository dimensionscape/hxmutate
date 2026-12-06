package places;

import hxmutate.Manifest;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/**
	Finding the files `mutate` matches looks only in the folders a pattern can reach, so a big project
	(Lime's `project/lib`, with paths past the system's longest) is never walked whole.
**/
class TestMatching extends utest.Test {
	static inline var ROOT = "bin/matching";

	function setupClass() {
		for (f in ["src/a/One.hx", "src/b/Two.hx", "other/Three.hx", "Four.hx"]) {
			var path = ROOT + "/" + f;
			var dir = haxe.io.Path.directory(path);
			if (!FileSystem.exists(dir))
				FileSystem.createDirectory(dir);
			File.saveContent(path, "class X {}");
		}
	}

	function testWalkRoots() {
		Assert.same(["src/lime/tools"], Manifest.walkRoots(["src/lime/tools/Asset.hx"]));
		Assert.same(["src"], Manifest.walkRoots(["src/**/*.hx", "src/lime/tools/Asset.hx"]));
		Assert.same([""], Manifest.walkRoots(["*.hx", "src/**/*.hx"]));
		Assert.same(["lib", "src/a"], sorted(Manifest.walkRoots(["src/a/*.hx", "lib/**"])));
	}

	function testMatchingLooksOnlyWhereAPatternReaches() {
		Assert.same(["src/a/One.hx"], Manifest.matching(ROOT, ["src/a/*.hx"]));
		Assert.same(["src/a/One.hx", "src/b/Two.hx"], sorted(Manifest.matching(ROOT, ["src/**/*.hx"])));
		Assert.same(["Four.hx"], Manifest.matching(ROOT, ["*.hx"]));
		Assert.same([], Manifest.matching(ROOT, ["nowhere/*.hx"]));
	}

	function testNotInBuildCountsTheMatchesTheBuildLacks() {
		Assert.equals(1, Manifest.notInBuild(ROOT, ["src/**/*.hx"], [{file: "src/a/One.hx", hash: ""}]));
	}

	static function sorted(a:Array<String>):Array<String> {
		var b = a.copy();
		b.sort((x, y) -> x < y ? -1 : x > y ? 1 : 0);
		return b;
	}
}
