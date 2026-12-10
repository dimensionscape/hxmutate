package hxcpp;

import hxmutate.Failure;
import hxmutate.runner.Config;
import hxmutate.runner.Hxml;
import hxmutate.runner.Plan;
import utest.Assert;

using StringTools;

/** What an hxml with `-cpp` says about the build and the run (targets.md, "hxcpp"). **/
class TestCppPlan extends utest.Test {
	function analyse(text:String) {
		return Hxml.analyse(Hxml.parse(text, "test.hxml"));
	}

	function plan(hxml:String) {
		var cfg = Config.parse('{"hxml": "$hxml"}');
		return Plan.make(sys.FileSystem.fullPath("fixtures/hxcpp/plan").replace("\\", "/"), cfg, Sys.getCwd());
	}

	function exe(name:String):String {
		return name + (Sys.systemName() == "Windows" ? ".exe" : "");
	}

	function testCppIsAKeptBuild() {
		var a = analyse("-main a.Main\n-cpp bin/cpp\n--cmd bin/cpp/Main\n");
		Assert.equals("cpp", a.kind);
		Assert.equals("bin/cpp", a.out);
		Assert.equals("Main", a.main);
		Assert.isFalse(a.debug);
		Assert.same(["bin/cpp/Main"], a.cmds);
		Assert.equals("-main a.Main\n-cpp bin/cpp\n", a.build);
	}

	function testBothSpellings() {
		Assert.equals("out", analyse("--cpp out\n-main M").out);
		Assert.equals("neko", analyse("-neko x.n").kind);
		Assert.equals("x.n", analyse("--neko x.n").out);
		Assert.isNull(analyse("--interp").kind);
	}

	function testDebugIsSeenInEitherSpelling() {
		Assert.isTrue(analyse("-debug\n-cpp o").debug);
		Assert.isTrue(analyse("-D debug\n-cpp o").debug);
		Assert.isFalse(analyse("-D debugger\n-cpp o").debug);
	}

	function testWithNoCmdLineTheProgramHxcppBuiltRuns() {
		var p = plan("test.hxml");
		Assert.equals(1, p.test.length);
		Assert.equals(p.cppDir + "/" + exe("TestMain"), p.test[0].program);
		Assert.equals(p.program, p.test[0].program);
		Assert.isTrue(p.cppDir.endsWith("fixtures/hxcpp/plan/bin/cpp"));
		Assert.equals(p.workDir + "/build.hxml", p.buildHxml.path);
		Assert.equals("-cp src\n-main pack.TestMain\n-cpp bin/cpp\n", p.buildHxml.text);
	}

	function testADebugBuildHasDebugInItsName() {
		Assert.equals(plan("debug.hxml").cppDir + "/" + exe("TestMain-debug"), plan("debug.hxml").program);
	}

	function testCmdLinesAreWhatRuns() {
		var p = plan("cmd.hxml");
		Assert.equals(2, p.test.length);
		Assert.equals("bin/cpp/TestMain", p.test[0].program);
		Assert.same(["--quick"], p.test[0].args);
		Assert.equals("echo", p.test[1].program);
	}

	function testWithNoMainAndNoCmdLineItIsAnError() {
		try {
			plan("nomain.hxml");
			Assert.fail("no error");
		} catch (f:Failure) {
			Assert.stringContains("-cpp but no -main and no --cmd line", f.message);
		}
	}

	function testTheTypeCheckIsTheBuildItself() {
		var p = plan("test.hxml");
		Assert.equals("haxe", p.typeCheck.program);
		Assert.equals(p.workDir + "/build.hxml", p.typeCheck.args[p.typeCheck.args.length - 1]);
		Assert.equals(-1, p.typeCheck.args.indexOf("--no-output"));
	}
}
