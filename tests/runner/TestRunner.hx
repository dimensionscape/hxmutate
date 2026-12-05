package runner;

import hxmutate.runner.Runner;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/** A whole run: the exit status, what is printed, and where the report goes. **/
class TestRunner extends FixtureTest {
	function testThresholdBreak() {
		Assert.equals(1, run("runner/threshold"));
		Assert.equals("report: out/report/mutation.html", out[out.length - 1]);
		Assert.isTrue(FileSystem.exists("fixtures/runner/threshold/out/report/mutation.json"));
		Assert.same(["hxmutate: mutation score 0.0% is below thresholds.break, 50"], err);
	}

	function testUtestProjectNeedsOnlyTheHxml() {
		Assert.equals(0, run("runner/utest"));
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
	}

	function testMissingConfig() {
		Assert.equals(2, run("no-such-project"));
		Assert.isTrue(err[0].startsWith("hxmutate: error: no folder at"));
		Assert.equals(2, Runner.run("tests", Sys.getCwd(), s -> {}, s -> err.push(s)));
		Assert.isTrue(err[1].startsWith("hxmutate: error: hxmutate.json: not found in"));
	}
}
