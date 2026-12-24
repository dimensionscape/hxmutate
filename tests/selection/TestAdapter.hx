package selection;

import hxmutate.UtestHook;
import hxmutate.runner.Exec;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	The utest adapter, in a project built with the hook and run by hand: which tests run for the
	patterns of `HXMUTATE_TESTS`, what `HXMUTATE_RESULTS` says, and that the hook finds utest.
**/
class TestAdapter extends utest.Test {
	/** Builds and runs `fixtures/selection/FIXTURE` with the hook; returns the exit status, and what the files hold. **/
	function run(fixture:String, ?patterns:Array<String>, fail = false) {
		var cwd = Sys.getCwd();
		var lib = FileSystem.fullPath(cwd) + "/src";
		var dir = FileSystem.fullPath("fixtures/selection/" + fixture);
		var work = dir + "/out/adapter";
		if (!FileSystem.exists(dir + "/out"))
			FileSystem.createDirectory(dir + "/out");
		if (!FileSystem.exists(work))
			FileSystem.createDirectory(work);
		var results = work + "/results.txt", log = work + "/log.txt", tests = work + "/tests.txt", settings = work + "/settings.json";
		for (f in [results, log, tests, settings, work + "/" + UtestHook.FRAMEWORK])
			if (FileSystem.exists(f))
				FileSystem.deleteFile(f);
		File.saveContent(settings, "{}");
		if (patterns != null)
			File.saveContent(tests, patterns.join("\n") + "\n");
		Sys.putEnv("HXMUTATE_ACTIVE", "");
		Sys.putEnv("HXMUTATE_TESTS", patterns == null ? "" : tests);
		Sys.putEnv("HXMUTATE_RESULTS", results);
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", log);
		Sys.putEnv("HXMUTATE_FIXTURE_FAIL", fail ? "1" : "");
		Sys.setCwd(dir);
		var r = Exec.run("haxe", ["-cp", lib, "-D", "hxmutate_settings=" + settings, "--macro", "hxmutate.UtestHook.install()", "test.hxml"], 120);
		Sys.setCwd(cwd);
		Sys.putEnv("HXMUTATE_TESTS", "");
		Sys.putEnv("HXMUTATE_RESULTS", "");
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", "");
		Sys.putEnv("HXMUTATE_FIXTURE_FAIL", "");
		function lines(f:String)
			return FileSystem.exists(f) ? [for (l in File.getContent(f).split("\n")) if (l.trim() != "") l.trim()] : [];
		return {
			code: r.code,
			out: r.stdout + r.stderr,
			results: [for (l in lines(results)) if (!l.startsWith("start	")) withoutSeconds(l)],
			started: [for (l in lines(results)) if (l.startsWith("start	")) l.substr(6)],
			log: lines(log),
			framework: FileSystem.exists(work + "/" + UtestHook.FRAMEWORK) ? File.getContent(work + "/" + UtestHook.FRAMEWORK) : null
		};
	}

	/** A `test` line ends with the seconds the test took, which `time.md`'s limit for each test is made from. **/
	static function withoutSeconds(line:String):String {
		if (!line.startsWith("test\t"))
			return line;
		var f = line.split("\t");
		var seconds = Std.parseFloat(f[3]);
		Assert.isTrue(f.length == 4 && seconds >= 0 && seconds < 60, line);
		return f.slice(0, 3).join("\t");
	}

	function testEveryTestRunsWithNoFile() {
		var r = run("classes");
		Assert.equals(0, r.code);
		Assert.same([
			"test\tCalcTest.testAdult\tpass",
			"test\tCalcTest.testAskedToFail\tpass",
			"test\tCalcTest.testBoth\tpass",
			"test\tCalcTest.testChild\tpass",
			"test\tTableTest.testSquares\tpass",
			"test\tWordsTest.testBlank\tpass",
			"test\tWordsTest.testLonger\tpass"
		], sortedWithin(r.results));
		Assert.same(["WordsTest.setupClass"], r.log);
	}

	/** The baseline names the last test that started when it runs too long (hxmutate.md, Baseline): each test writes a `start` line as it begins. **/
	function testEachTestWritesAStartLineBeforeItsResult() {
		var r = run("classes", ["WordsTest.testBlank"]);
		Assert.same(["WordsTest.testBlank"], r.started);
		Assert.equals(7, run("classes").started.length);
	}

	function testTheHookLeavesTheWordUtest() {
		Assert.equals("utest", run("classes").framework);
	}

	function testAClassNotSelectedIsSkippedWholeWithItsSetupClass() {
		var r = run("classes", ["CalcTest.*"]);
		Assert.equals(0, r.code);
		Assert.equals(4, r.results.length);
		Assert.isTrue(Lambda.foreach(r.results, l -> l.startsWith("test\tCalcTest.")));
		Assert.same([], r.log);
	}

	function testAMethodIsRunAlone() {
		var r = run("classes", ["WordsTest.testBlank"]);
		Assert.equals(0, r.code);
		Assert.same(["test\tWordsTest.testBlank\tpass"], r.results);
		Assert.same(["WordsTest.setupClass"], r.log);
	}

	function testTheFailingTestIsNamed() {
		var r = run("classes", ["CalcTest.*"], true);
		Assert.equals(1, r.code);
		Assert.contains("test\tCalcTest.testAskedToFail\tfail", r.results);
		Assert.contains("test\tCalcTest.testAdult\tpass", r.results);
	}

	function testASelectedClassBringsTheClassesItDependsOn() {
		var r = run("depends", ["ChildTest.*"]);
		Assert.equals(0, r.code);
		Assert.same(["test\tChildTest.testBig\tpass", "test\tParentTest.testItRuns\tpass"], sortedWithin(r.results.filter(l -> l.startsWith("test"))));
		Assert.contains("depends\tChildTest\tParentTest", r.results);
		var alone = run("depends", ["ParentTest.*"]);
		Assert.equals(0, alone.code);
		Assert.same(["test\tParentTest.testItRuns\tpass"], alone.results.filter(l -> l.startsWith("test")));
	}

	function testAListOfOnlyExclusionsRunsTheOtherTests() {
		var all = run("classes", null).results.filter(l -> l.startsWith("test\t"));
		var r = run("classes", ["!WordsTest.*"]);
		Assert.equals(0, r.code);
		var left = all.filter(l -> !l.startsWith("test\tWordsTest."));
		Assert.isTrue(left.length > 0 && left.length < all.length);
		Assert.same(sortedWithin(left), sortedWithin(r.results.filter(l -> l.startsWith("test\t"))));
	}

	function testNoTestPickedRunsNoTest() {
		var r = run("classes", ["NoSuchTest.*"]);
		Assert.notEquals(0, r.code);
		Assert.same([], r.results);
	}

	/** The order tests ran in is utest's; compare as sets by sorting. **/
	function sortedWithin(lines:Array<String>):Array<String> {
		var l = lines.copy();
		l.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return l;
	}
}
