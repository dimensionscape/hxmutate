package builds;

import hxmutate.Failure;
import hxmutate.runner.Config;
import utest.Assert;

/** `builds` in `hxmutate.json`: what it takes, what it refuses, and the tests patterns that name a build. **/
class TestBuildsConfig extends utest.Test {
	function fails(text:String):String {
		try {
			Config.parse(text);
		} catch (f:Failure) {
			return f.message;
		}
		return null;
	}

	function testBuilds() {
		var s = Config.parse('{"builds": [{"name": "tools", "dir": "tests/tools", "hxml": "test.hxml"}, {"name": "unit", "dir": "tests/unit/", "lime": {"target": "neko", "args": ["-release"]}, "run": ["neko", "x.n"]}]}');
		Assert.equals(2, s.builds.length);
		Assert.equals("tools", s.builds[0].name);
		Assert.equals("tests/tools", s.builds[0].dir);
		Assert.equals("test.hxml", s.builds[0].hxml);
		Assert.isNull(s.builds[0].lime);
		Assert.isNull(s.builds[0].run);
		Assert.equals("tests/unit", s.builds[1].dir);
		Assert.equals("neko", s.builds[1].lime.target);
		Assert.same(["-release"], s.builds[1].lime.args);
		Assert.same(["neko", "x.n"], s.builds[1].run);
		Assert.isNull(s.hxml);
		Assert.isNull(s.lime);
	}

	function testADefaultDir() {
		Assert.equals(".", Config.parse('{"builds": [{"name": "a", "hxml": "a.hxml"}]}').builds[0].dir);
	}

	function testNoBuildsIsNull() {
		Assert.isNull(Config.parse('{"hxml": "t.hxml"}').builds);
	}

	function testBuildsTakeThePlaceOfTheOthers() {
		for (f in ['"hxml": "t.hxml"', '"lime": {"target": "neko"}', '"dir": "x"', '"run": ["a"]'])
			Assert.stringContains('field "builds" takes the place of', fails('{"builds": [{"name": "a", "hxml": "a.hxml"}], $f}'));
	}

	function testErrors() {
		Assert.equals('hxmutate.json: field "builds" must be a list of builds: objects with a "name" and an "hxml" or a "lime"', fails('{"builds": []}'));
		Assert.equals('hxmutate.json: field "builds" must be a list of builds: objects with a "name" and an "hxml" or a "lime"', fails('{"builds": "a"}'));
		Assert.equals('hxmutate.json: field "builds[0]" must be an object with a "name" and an "hxml" or a "lime"', fails('{"builds": ["a"]}'));
		Assert.equals('hxmutate.json: field "builds[1].name" is required', fails('{"builds": [{"name": "a", "hxml": "a.hxml"}, {"hxml": "b.hxml"}]}'));
		Assert.stringContains('field "builds[0].name" must be a name', fails('{"builds": [{"name": "a:b", "hxml": "a.hxml"}]}'));
		Assert.stringContains('field "builds[0].name" must be a name', fails('{"builds": [{"name": "a/b", "hxml": "a.hxml"}]}'));
		Assert.stringContains('field "builds[0].name" must be a name', fails('{"builds": [{"name": "", "hxml": "a.hxml"}]}'));
		Assert.equals('hxmutate.json: two builds are named "a"', fails('{"builds": [{"name": "a", "hxml": "a.hxml"}, {"name": "a", "hxml": "b.hxml"}]}'));
		Assert.equals('hxmutate.json: build "a" needs one of the fields "hxml" and "lime"', fails('{"builds": [{"name": "a"}]}'));
		Assert.stringContains('can\'t both be set', fails('{"builds": [{"name": "a", "hxml": "a.hxml", "lime": {"target": "neko"}}]}'));
		Assert.equals('hxmutate.json: unknown field "builds[0].tests"', fails('{"builds": [{"name": "a", "hxml": "a.hxml", "tests": []}]}'));
		Assert.equals('hxmutate.json: field "builds[0].run" must be a command: a list of strings, the program first', fails('{"builds": [{"name": "a", "hxml": "a.hxml", "run": []}]}'));
		Assert.equals('hxmutate.json: field "builds[0].lime.target" is required', fails('{"builds": [{"name": "a", "lime": {}}]}'));
		Assert.equals('hxmutate.json: one of the fields "hxml", "lime" and "builds" is required', fails('{}'));
	}

	function testPrepareOfABuildOrShared() {
		var s = Config.parse('{"prepare": ["make"], "builds": [{"name": "a", "hxml": "a.hxml", "prepare": ["haxe", "--run", "A"]}, {"name": "b", "hxml": "b.hxml"}]}');
		Assert.same(["haxe", "--run", "A"], s.builds[0].prepare);
		Assert.isNull(s.builds[1].prepare);
		var e = Config.expand(s);
		Assert.same(["haxe", "--run", "A"], e[0].cfg.prepare);
		Assert.same(["make"], e[1].cfg.prepare);
		Assert.equals('hxmutate.json: field "builds[0].prepare" must be a command: a list of strings, the program first', fails('{"builds": [{"name": "a", "hxml": "a.hxml", "prepare": []}]}'));
	}

	function testOneBuildIsAPlainBuild() {
		var s = Config.parse('{"builds": [{"name": "a", "dir": "d", "hxml": "a.hxml", "run": ["x"]}], "tests": ["a:m.*", "!a:m.Slow*", "n.*"]}');
		var e = Config.expand(s);
		Assert.equals(1, e.length);
		Assert.isNull(e[0].name);
		Assert.equals("d", e[0].cfg.dir);
		Assert.equals("a.hxml", e[0].cfg.hxml);
		Assert.same(["x"], e[0].cfg.run);
		// Its name may be in a pattern all the same, and a name that isn't its own is an error.
		Assert.same(["m.*", "!m.Slow*", "n.*"], e[0].cfg.tests);
		Assert.stringContains('names the build "c" in "c:m.*", which isn\'t in builds: they are a', fails('{"builds": [{"name": "a", "hxml": "a.hxml"}], "tests": ["c:m.*"]}'));
	}

	function testNoBuildsIsOneUnnamedBuild() {
		var e = Config.expand(Config.parse('{"hxml": "t.hxml"}'));
		Assert.equals(1, e.length);
		Assert.isNull(e[0].name);
		Assert.equals("t.hxml", e[0].cfg.hxml);
	}

	function testEveryBuildHasItsOwnAndTheRestIsShared() {
		var s = Config.parse('{"builds": [{"name": "a", "dir": "x", "hxml": "a.hxml"}, {"name": "b", "dir": "y", "lime": {"target": "neko"}}], "mutate": ["lib/**/*.hx"], "timeoutMS": 100}');
		var e = Config.expand(s);
		Assert.equals(2, e.length);
		Assert.equals("a", e[0].name);
		Assert.equals("x", e[0].cfg.dir);
		Assert.equals("a.hxml", e[0].cfg.hxml);
		Assert.isNull(e[0].cfg.lime);
		Assert.equals("b", e[1].name);
		Assert.equals("y", e[1].cfg.dir);
		Assert.isNull(e[1].cfg.hxml);
		Assert.equals("neko", e[1].cfg.lime.target);
		for (b in e) {
			Assert.same(["lib/**/*.hx"], b.cfg.mutate);
			Assert.equals(100.0, b.cfg.timeoutMS);
			Assert.isNull(b.cfg.builds);
		}
	}

	function testATestPatternWithNoBuildNameAppliesToEveryBuild() {
		var s = Config.parse('{"builds": [{"name": "tools", "hxml": "a.hxml"}, {"name": "unit", "hxml": "b.hxml"}], "tests": ["tools:*", "unit:math.*", "!unit:math.Slow*", "common.*", "!common.Slow*"]}');
		var e = Config.expand(s);
		Assert.same(["*", "common.*", "!common.Slow*"], e[0].cfg.tests);
		Assert.same(["math.*", "!math.Slow*", "common.*", "!common.Slow*"], e[1].cfg.tests);
	}

	function testABuildWithNoPatternKeepsAllItsTests() {
		var e = Config.expand(Config.parse('{"builds": [{"name": "a", "hxml": "a.hxml"}, {"name": "b", "hxml": "b.hxml"}], "tests": ["b:m.*"]}'));
		Assert.same([], e[0].cfg.tests);
		Assert.same(["m.*"], e[1].cfg.tests);
	}

	function testAPatternMustNameABuild() {
		var two = '"builds": [{"name": "a", "hxml": "a.hxml"}, {"name": "b", "hxml": "b.hxml"}]';
		Assert.stringContains('names the build "c" in "c:m.*", which isn\'t in builds: they are a, b', fails('{$two, "tests": ["c:m.*"]}'));
		Assert.stringContains('names the build "c" in "!c:m.*"', fails('{$two, "tests": ["!c:m.*"]}'));
		Assert.stringContains('needs a test pattern', fails('{$two, "tests": ["a:"]}'));
		Assert.isNull(fails('{$two, "tests": ["a:m.*", "b:*"]}'));
	}
}
