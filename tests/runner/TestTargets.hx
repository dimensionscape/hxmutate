package runner;

import hxmutate.Failure;
import hxmutate.runner.Hxml;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/** What the hxml says decides how the run goes (hxmutate.md, "Targets"). **/
class TestTargets extends FixtureTest {
	function plan(text:String) {
		return Hxml.analyse(Hxml.parse(text, "test.hxml"));
	}

	function refused(text:String):String {
		try {
			plan(text);
		} catch (f:Failure) {
			return f.message;
		}
		return null;
	}

	function testInterpAndRunKeepNoBuild() {
		Assert.isNull(plan("-main A\n--interp").kind);
		Assert.isNull(plan("-main A\n--run A").kind);
	}

	function testNekoBuildKeepsCmdLinesAside() {
		var p = plan("# a comment\n-main A\n-neko bin/t.n\n--cmd neko bin/t.n\n-cmd echo done");
		Assert.equals("neko", p.kind);
		Assert.equals("bin/t.n", p.out);
		Assert.same(["neko bin/t.n", "echo done"], p.cmds);
		Assert.equals("-main A\n-neko bin/t.n\n", p.build);
	}

	function testSplitCommand() {
		Assert.same(["neko", "a b/t.n", "x"], Hxml.splitCommand('neko "a b/t.n" x'));
	}

	function testRefusals() {
		Assert.stringContains("test.hxml:2: --next", refused("-main A\n--next\n--interp"));
		Assert.stringContains("test.hxml:1: --connect", refused("--connect 6123\n--interp"));
		Assert.stringContains("test.hxml:2: -hl", refused("-main A\n-hl out.hl"));
		Assert.stringContains("test.hxml:1: --each", refused("--each\n--interp"));
	}

	function testNextIsAnError() {
		Assert.equals(2, run("runner/next"));
		Assert.equals(1, err.length);
		Assert.stringContains("test.hxml:4: --next", err[0]);
		Assert.isFalse(FileSystem.exists("fixtures/runner/next/reports"));
	}

	function testConnectIsAnError() {
		Assert.equals(2, run("runner/connect"));
		Assert.stringContains("test.hxml:1: --connect", err[0]);
	}

	function testOtherTargetIsAnError() {
		Assert.equals(2, run("runner/othertarget"));
		Assert.stringContains("test.hxml:4: -python", err[0]);
	}

	function testNekoBuildsOnce() {
		Assert.equals(0, run("runner/neko"));
		Assert.isTrue(FileSystem.exists("fixtures/runner/neko/bin/test.n"));
		// These projects have no test framework: perTest says so once, before the mutants.
		out.remove('hxmutate: no test framework found: coverageAnalysis is "all"');
		out.remove('hxmutate: building the tests');
		out.remove('hxmutate: using the last build: nothing it was made from has changed');
		out.remove('hxmutate: running the tests without mutants');
		Assert.equals("hxmutate: 1 mutant to run", out[0]);
		Assert.stringContains("Killed", out[1]);
	}

	function testRunNeedsAKeptBuild() {
		Assert.equals(2, run("runner/runinterp"));
		Assert.stringContains('field "run" needs a build that is kept', err[0]);
	}

	function testRunReplacesTheTestCommand() {
		Assert.equals(0, run("runner/nekorun"));
		// These projects have no test framework: perTest says so once, before the mutants.
		out.remove('hxmutate: no test framework found: coverageAnalysis is "all"');
		out.remove('hxmutate: building the tests');
		out.remove('hxmutate: using the last build: nothing it was made from has changed');
		out.remove('hxmutate: running the tests without mutants');
		Assert.stringContains("Killed", out[1]);
	}
}
