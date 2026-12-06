package selection;

import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** `tests` and `--tests` (coverage.md, "Choosing tests") and the first failure ending a run ("First failure"). **/
class TestChosenTests extends FixtureTest {
	function runWith(v:String, ?tests:Array<String>):Int {
		out = [];
		err = [];
		return hxmutate.runner.Runner.run("fixtures/" + v, Sys.getCwd(), s -> out.push(s), s -> err.push(s), tests == null ? null : {tests: tests});
	}

	function statuses(v:String):Array<String> {
		var all = [];
		var files = report(v).files;
		for (file in Reflect.fields(files))
			for (m in (Reflect.field(files, file).mutants : Array<Dynamic>))
				all.push(file + " " + m.status);
		all.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return all;
	}

	function testATestNotChosenLeavesItsMutantsWithNoCoverage() {
		var v = Variant.make("selection/choose", "tests-list", {tests: ["*", "!WordsTest.*"]});
		Assert.equals(0, run(v));
		var s = statuses(v);
		Assert.equals(3, s.filter(l -> l.startsWith("src/Calc.hx") && l != "src/Calc.hx NoCoverage").length);
		Assert.equals(3, s.filter(l -> l == "src/Words.hx NoCoverage").length);
	}

	function testTheOptionReplacesTheList() {
		var v = Variant.make("selection/choose", "tests-option", {tests: ["*"]});
		Assert.equals(0, runWith(v, ["CalcTest.*"]));
		Assert.equals(3, statuses(v).filter(l -> l == "src/Words.hx NoCoverage").length);
	}

	function testWithNoFrameworkItIsAnError() {
		Assert.equals(2, runWith("runner/neko", ["*"]));
		Assert.isTrue(err.filter(l -> l.indexOf("needs a test framework") >= 0).length == 1, err.join("\n"));
	}

	function testARunStopsAtTheFirstFailure() {
		var log = "fixtures/selection/out/first.log";
		var v = Variant.make("selection/first", "first-failure", {});
		if (FileSystem.exists(log))
			FileSystem.deleteFile(log);
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", FileSystem.fullPath("fixtures/selection/out") + "/first.log");
		var status = run(v);
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", "");
		Assert.equals(0, status);
		Assert.same(["src/Flag.hx Killed"], statuses(v));
		Assert.equals(3, File.getContent(log).trim().split("\n").length);
	}
}
