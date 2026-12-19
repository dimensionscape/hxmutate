package builds;

import hxmutate.runner.Runner;
import utest.Assert;

using StringTools;

/**
	A run of many builds over the same sources keeps its memory in check. Neko on Windows stops dead, with no
	message, when its heap reaches about 1.75 GB, and OpenFL's 26 builds of 21,600 mutants each got there:
	every build held its whole list of mutants, about 3 KB a mutant, though the builds list the same ones.
**/
class TestBuildsMemory extends FixtureTest {
	static inline var DIR = "fixtures/builds/many";

	function teardown() {
		for (f in [".hxmutate", "reports"])
			hxmutate.Files.deleteAll(DIR + "/" + f);
	}

	/** The memory in use, in MB, once the garbage is gone. **/
	static function used():Float {
		neko.vm.Gc.run(true);
		var s = neko.vm.Gc.stats();
		return (s.heap - s.free) / (1024 * 1024);
	}

	/**
		Six builds of the same 400 mutants. The memory in use is read as each build starts and once the last is
		made (the first baseline starts): a build used to add more than a megabyte, and now adds nothing worth naming.
	**/
	function testABuildKeepsLittle() {
		var marks:Array<Float> = [];
		out = [];
		err = [];
		var cwd = Sys.getCwd();
		try {
			Runner.run(DIR, cwd, s -> {
				out.push(s);
				if (s.startsWith("hxmutate: building ")) {
					marks.push(used());
				} else if (s.endsWith("running the tests without mutants")) {
					marks.push(used());
					throw "enough";
				}
			}, s -> err.push(s), {concurrency: 1});
		} catch (e:String) {
			Assert.equals("enough", e);
		}
		Sys.setCwd(cwd);
		Assert.equals(7, marks.length, out.join("\n") + err.join("\n"));
		var each = (marks[6] - marks[1]) / 5;
		Assert.isTrue(each < 0.25, 'each build added $each MB: ' + marks.map(m -> Math.round(m * 10) / 10).join(", "));
	}
}
