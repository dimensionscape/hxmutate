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
		Assert.equals("mutation score: 100.0% (100.0% of covered)", out[out.length - 2]);
	}

	function testHxmlRunsFromDir() {
		Assert.equals(0, run("runner/subdir"));
		var r = report("runner/subdir");
		var files = [for (f in Reflect.fields(r.files)) f];
		Assert.same(["src/Gate.hx"], files);
		Assert.isTrue(Left.nothing("fixtures/runner/subdir/.hxmutate"));
	}

	function testNothingToMutateIsAnError() {
		Assert.equals(2, run("runner/nothing"));
		Assert.same(["hxmutate: error: nothing to mutate: mutate matches 0 files"], err);
		Assert.isFalse(FileSystem.exists("fixtures/runner/nothing/reports"));
	}

	function testExitTwoLeavesNothingBehind() {
		Assert.equals(2, run("runner/failing"));
		Assert.isFalse(FileSystem.exists("fixtures/runner/failing/reports"));
		Assert.isTrue(Left.nothing("fixtures/runner/failing/.hxmutate"));
	}

	function testTheRunSaysWhatItIsStarting() {
		// An earlier run's build is kept and would be used (`hxmutate.md`, "Targets"): this one starts with none.
		hxmutate.Files.deleteAll("fixtures/runner/threshold/.hxmutate");
		Assert.equals(1, run("runner/threshold"));
		var b = out.indexOf("hxmutate: building the tests"), r = out.indexOf("hxmutate: running the tests without mutants");
		Assert.equals(0, b);
		Assert.isTrue(r > b);
		Assert.isTrue(out[r + 1] == 'hxmutate: no test framework found: coverageAnalysis is "all"' || out[r + 1].startsWith("hxmutate: 1 mutant to run"));
	}

	function testProgress() {
		Assert.equals(1, run("runner/threshold"));
		// These projects have no test framework: perTest says so once, before the mutants.
		out.remove('hxmutate: no test framework found: coverageAnalysis is "all"');
		out.remove('hxmutate: building the tests');
		out.remove('hxmutate: using the last build: nothing it was made from has changed');
		out.remove('hxmutate: running the tests without mutants');
		Assert.isTrue(out[0] == "hxmutate: 1 mutant to run");
		Assert.isTrue(out[1].startsWith("[1/1] "));
		Assert.isTrue(Left.nothing("fixtures/runner/threshold/.hxmutate"));
	}

	/**
		Thread 60fec781e6c4: a run stopped at the limit (about 1 s here) is run once more with three
		times the limit, and the second run decides. `nap` sleeps 2 s, which is between the two: it
		must come out Survived, not Timeout, and its duration is the second run's. `spin` loops
		forever: it is stopped twice, so Timeout.
	**/
	function testTimeoutIsConfirmedBySecondRun() {
		Assert.equals(0, run("runner/recheck"));
		var mutants:Array<Dynamic> = Reflect.field(report("runner/recheck").files, "src/Gate.hx").mutants;
		Assert.same(["Survived", "Timeout"], [for (m in mutants) m.status]);
		Assert.isTrue(mutants[0].duration >= 2000);
	}

	/** An error that isn't hxmutate's own still gives back the folder the caller was in. **/
	function testAnyErrorGivesBackTheFolder() {
		var cwd = Sys.getCwd();
		var thrown:Dynamic = null;
		try
			Runner.run("fixtures/runner/threshold", cwd, s -> throw "boom", s -> {})
		catch (e:Dynamic)
			thrown = e;
		Assert.equals("boom", thrown);
		Assert.equals(cwd, Sys.getCwd());
		removeAll("fixtures/runner/threshold/.hxmutate");
	}

	static function removeAll(path:String):Void {
		if (!FileSystem.exists(path))
			return;
		for (f in FileSystem.readDirectory(path))
			FileSystem.isDirectory('$path/$f') ? removeAll('$path/$f') : FileSystem.deleteFile('$path/$f');
		FileSystem.deleteDirectory(path);
	}

	function testMissingConfig() {
		Assert.equals(2, run("no-such-project"));
		Assert.isTrue(err[0].startsWith("hxmutate: error: no folder at"));
		Assert.equals(2, Runner.run("tests", Sys.getCwd(), s -> {}, s -> err.push(s)));
		Assert.isTrue(err[1].startsWith("hxmutate: error: hxmutate.json: not found in"));
	}
}
