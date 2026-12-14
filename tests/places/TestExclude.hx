package places;

import hxmutate.Manifest;
import utest.Assert;

using StringTools;

/** `!` in `mutate` (hxmutate.md, Configuration): a file is mutated when a pattern without `!` matches it and none with it does. **/
class TestExclude extends FixtureTest {
	static inline var ROOT = "fixtures/places/exclude";

	function runWith(fixture:String, options:hxmutate.runner.Cli.Options):Int {
		out = [];
		err = [];
		return hxmutate.runner.Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), options);
	}

	function testBangLeavesOutTheFilesItMatches() {
		Assert.same(["src/Calc.hx"], Manifest.matching(ROOT, ["src/**/*.hx", "!src/Macro.hx"]));
	}

	function testOrderOfPatternsDoesNotMatter() {
		Assert.same(["src/Calc.hx"], Manifest.matching(ROOT, ["!src/Macro.hx", "src/**/*.hx"]));
		Assert.same(["src/Calc.hx"], Manifest.matching(ROOT, ["src/**/*.hx", "!src/Macro.hx", "src/Macro.hx"]));
	}

	function testOnlyBangPatternsMatchNothing() {
		Assert.same([], Manifest.matching(ROOT, ["!src/Macro.hx"]));
	}

	function testUnmatchedPatterns() {
		Assert.same([], Manifest.unmatched(ROOT, ["src/**/*.hx", "!src/Macro.hx"]));
		Assert.same(["!src/Gone.hx", "lib/*.hx"], Manifest.unmatched(ROOT, ["src/**/*.hx", "!src/Gone.hx", "lib/*.hx"]));
		Assert.equals('hxmutate: warning: "!src/Gone.hx" in mutate matches no file', Manifest.unmatchedWarning("!src/Gone.hx"));
	}

	/** The warning names each pattern that matches no file, from the configuration, and the run goes on. **/
	function testListWarnsAndGoesOn() {
		Assert.equals(0, runWith("places/exclude", {list: true}));
		Assert.same([
			'hxmutate: warning: "!src/Gone.hx" in mutate matches no file',
			'hxmutate: warning: "lib/*.hx" in mutate matches no file'
		], [for (l in out.concat(err)) if (l.indexOf("warning") >= 0) l]);
		var lines = [for (l in out) if (l.indexOf(" EqualityOperator ") >= 0) l];
		Assert.isTrue(lines.length > 0);
		for (l in lines)
			Assert.isTrue(l.indexOf(" src/Calc.hx:") > 0, l);
		Assert.isTrue(out.length > 0 && out[out.length - 1].indexOf("in 1 file") > 0, out.join("\n"));
	}

	function testCommandLineMutateHoldsToo() {
		Assert.equals(0, runWith("places/exclude", {list: true, mutate: ["!src/Calc.hx", "src/*.hx", "!src/Nope.hx"]}));
		Assert.same(['hxmutate: warning: "!src/Nope.hx" in mutate matches no file'], [for (l in out.concat(err)) if (l.indexOf("warning") >= 0) l]);
		Assert.isTrue(out.length > 0 && out[out.length - 1].indexOf("in 1 file") > 0, out.join("\n"));
		for (l in out)
			Assert.isTrue(l.indexOf("src/Calc.hx") < 0, l);
	}
}
