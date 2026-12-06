package lime;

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
}
