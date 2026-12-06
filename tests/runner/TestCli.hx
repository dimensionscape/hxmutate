package runner;

import hxmutate.runner.Cli;
import hxmutate.runner.Runner;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/** The command line's options: `--list` and `--mutate` (hxmutate.md, "Command line"). **/
class TestCli extends FixtureTest {
	function start() {
		out = [];
		err = [];
	}

	/** `haxelib run hxmutate --list` over `fixtures/FIXTURE`, with `--mutate` patterns when given. **/
	function list(fixture:String, ?mutate:Array<String>):Int {
		start();
		return Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {list: true, mutate: mutate});
	}

	function testParse() {
		var o = Cli.parse(["--list", "--mutate", "src/**/*.hx", "--mutate", "lib/a.hx"]);
		Assert.isTrue(o.list);
		Assert.same(["src/**/*.hx", "lib/a.hx"], o.mutate);
		Assert.isNull(o.error);
	}

	function testParseTests() {
		Assert.same(["math.*", "!math.A.*"], Cli.parse(["--tests", "math.*", "--tests", "!math.A.*"]).tests);
		Assert.equals("--tests needs a pattern, such as math.*", Cli.parse(["--tests"]).error);
	}

	function testParseNothing() {
		var o = Cli.parse([]);
		Assert.isFalse(o.list);
		Assert.isNull(o.mutate);
		Assert.isNull(o.error);
	}

	function testParseErrors() {
		Assert.stringContains("unknown option --bogus", Cli.parse(["--bogus"]).error);
		Assert.stringContains("unknown option --mutate=src", Cli.parse(["--mutate=src"]).error);
		Assert.stringContains("--mutate needs a pattern", Cli.parse(["--mutate"]).error);
		Assert.stringContains("--mutate needs a pattern", Cli.parse(["--mutate", "--list"]).error);
		Assert.stringContains("unexpected argument stray", Cli.parse(["stray"]).error);
	}

	function testOptionErrorIsExitTwo() {
		start();
		Assert.equals(2, Runner.run("fixtures/runner/threshold", Sys.getCwd(), s -> out.push(s), s -> err.push(s), Cli.parse(["--bogus"])));
		Assert.same(["hxmutate: error: unknown option --bogus"], err);
		Assert.isFalse(FileSystem.exists("fixtures/runner/threshold/reports"));
	}

	function testListPrintsEachMutantThenTheCount() {
		Assert.equals(0, list("runner/threshold"));
		Assert.equals(2, out.length);
		Assert.isTrue(new EReg("^[0-9a-f]{12} ", "").match(out[0]));
		Assert.equals("src/Gate.hx:3:10 LogicalOperator a && b -> a || b", out[0].substr(out[0].indexOf(" ") + 1));
		Assert.equals("1 mutant in 1 file", out[1]);
		Assert.isFalse(FileSystem.exists("fixtures/runner/threshold/.hxmutate"));
		Assert.isFalse(FileSystem.exists("fixtures/runner/threshold/reports"));
	}

	function testListNeedsNoPassingTests() {
		// runner/failing's tests fail: a run would stop at the baseline, --list only type-checks
		Assert.equals(0, list("runner/failing"));
		Assert.isFalse(FileSystem.exists("fixtures/runner/failing/reports"));
		Assert.isFalse(FileSystem.exists("fixtures/runner/failing/.hxmutate"));
	}

	function testListMarksMutantsThatDoNotTypeCheck() {
		Assert.equals(0, list("build/nullsafe"));
		var bad = [for (l in out) if (l.endsWith(" CompileError")) l];
		Assert.equals(3, bad.length);
		Assert.stringContains("src/Name.hx:", bad[0]);
		Assert.isTrue(out[out.length - 1].startsWith(out.length - 1 + " mutants in "));
	}

	function testMutateReplacesTheConfiguredPatterns() {
		// runner/nothing's hxmutate.json matches lib/**, which has no files: the run has nothing to mutate
		Assert.equals(2, list("runner/nothing"));
		Assert.same(["hxmutate: error: nothing to mutate: mutate matches 0 files"], err);
		Assert.equals(0, list("runner/nothing", ["src/**/*.hx"]));
		Assert.equals("1 mutant in 1 file", out[out.length - 1]);
	}
}
