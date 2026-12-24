package lime;

import hxmutate.Failure;
import hxmutate.runner.Config;
import hxmutate.runner.Lime;
import utest.Assert;

/** The Lime commands hxmutate works out: no Lime needed. **/
class TestCommands extends utest.Test {
	function settings(json:String) {
		return Config.parse(json);
	}

	function testBuildCommand() {
		var cfg = settings('{"lime": {"target": "neko", "args": ["-release", "-Dname=value"]}}');
		var c = Lime.build(cfg, "/p/.hxmutate", "/p/.hxmutate/settings.json", "/h/src");
		Assert.equals("haxelib", c.program);
		Assert.same([
			"run", "lime", "build", "neko", "-release", "-Dname=value",
			"--app-path=/p/.hxmutate/build",
			"--source=/h/src",
			"--haxeflag=--macro hxmutate.Mutator.apply()",
			"--haxeflag=--macro hxmutate.UtestHook.install()",
			"-Dhxmutate_settings=/p/.hxmutate/settings.json"
		], c.args);
	}

	function testProjectFileComesBeforeTheTarget() {
		var cfg = settings('{"lime": {"target": "neko", "project": "tests/project.xml"}}');
		var c = Lime.build(cfg, "/p/.hxmutate", "/p/.hxmutate/settings.json", "/h/src");
		Assert.same(["run", "lime", "build", "tests/project.xml", "neko"], c.args.slice(0, 5));
	}

	function testTestRunStartsTheProgramInItsFolder() {
		var cfg = settings('{"lime": {"target": "neko"}}');
		var t = Lime.testRun(cfg, "C:/p/.hxmutate/build/neko/bin/App.exe");
		Assert.equals(1, t.length);
		Assert.equals("C:/p/.hxmutate/build/neko/bin/App.exe", t[0].program);
		Assert.same([], t[0].args);
		Assert.equals("C:/p/.hxmutate/build/neko/bin", t[0].cwd);
	}

	function testRunReplacesTheProgram() {
		var cfg = settings('{"lime": {"target": "neko"}, "run": ["xvfb-run", "-a", "./App"]}');
		var t = Lime.testRun(cfg, "/p/.hxmutate/build/neko/bin/App");
		Assert.equals(1, t.length);
		Assert.equals("xvfb-run", t[0].program);
		Assert.same(["-a", "./App"], t[0].args);
		Assert.equals("/p/.hxmutate/build/neko/bin", t[0].cwd);
	}

	function testNativeTargetsBuildWithTheSameCommand() {
		for (t in ["windows", "linux", "mac"]) {
			var cfg = settings('{"lime": {"target": "$t", "args": ["-release"]}}');
			var c = Lime.build(cfg, "/p/.hxmutate", "/p/.hxmutate/settings.json", "/h/src");
			Assert.same(["run", "lime", "build", t, "-release"], c.args.slice(0, 5));
			Assert.equals("/p/.hxmutate/build/" + t + "/obj", Lime.cppDir(cfg, "/p/.hxmutate"));
		}
	}

	function testHtml5BuildsWithTheSameCommandAndHasNoCppFolder() {
		var cfg = settings('{"lime": {"target": "html5", "args": ["-release"]}}');
		var c = Lime.build(cfg, "/p/.hxmutate", "/p/.hxmutate/settings.json", "/h/src");
		Assert.same(["run", "lime", "build", "html5", "-release"], c.args.slice(0, 5));
		Assert.equals("--app-path=/p/.hxmutate/build", c.args[5]);
		Assert.isNull(Lime.cppDir(cfg, "/p/.hxmutate"));
		// A target of no machine in particular: it builds anywhere.
		Lime.needThisMachine(cfg, "linux");
		Assert.pass();
	}

	function testNekoHasNoCppFolder() {
		Assert.isNull(Lime.cppDir(settings('{"lime": {"target": "neko"}}'), "/p/.hxmutate"));
	}

	function testAnotherMachinesTargetIsAnErrorThatNamesIt() {
		var cfg = settings('{"lime": {"target": "mac"}}');
		var message:String = null;
		try {
			Lime.needThisMachine(cfg, "windows");
		} catch (f:Failure) {
			message = f.message;
		}
		Assert.equals('hxmutate.json: field "lime.target" is "mac", which only builds and runs on a Mac machine, and this machine is Windows: use "windows"', message);
		// This machine's own target, and a target no machine is named for, are fine.
		Lime.needThisMachine(cfg, "mac");
		Lime.needThisMachine(settings('{"lime": {"target": "neko"}}'), "linux");
		Assert.pass();
	}

	function testTheWindowTipIsForWindowsAndMacOnly() {
		var tip = 'hxmutate: each test run opens a window. If your tests don\'t need one (a program that draws with OpenGL does), add "env": {"SDL_VIDEODRIVER": "dummy"} to hxmutate.json';
		var cfg = settings('{"lime": {"target": "neko"}}');
		Assert.equals(tip, Lime.windowTip(cfg, "windows"));
		Assert.equals(tip, Lime.windowTip(cfg, "mac"));
		Assert.isNull(Lime.windowTip(cfg, "linux"));
	}

	function testTheWindowTipIsLeftOutWhenTheProjectHasAnAnswer() {
		Assert.isNull(Lime.windowTip(settings('{"lime": {"target": "neko"}, "env": {"SDL_VIDEODRIVER": "dummy"}}'), "windows"));
		Assert.isNull(Lime.windowTip(settings('{"lime": {"target": "neko"}, "run": ["./App"]}'), "windows"));
		// A project that is not a Lime project, and a browser build, open no window.
		Assert.isNull(Lime.windowTip(settings('{"hxml": "test.hxml"}'), "windows"));
		Assert.isNull(Lime.windowTip(settings('{"lime": {"target": "html5"}}'), "windows"));
		// Another variable in env doesn't answer it.
		Assert.notNull(Lime.windowTip(settings('{"lime": {"target": "neko"}, "env": {"A": "b"}}'), "windows"));
	}
}