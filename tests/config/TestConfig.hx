package config;

import hxmutate.runner.Config;
import hxmutate.Failure;
import utest.Assert;

class TestConfig extends utest.Test {
	function fails(text:String):String {
		try {
			Config.parse(text);
		} catch (f:Failure) {
			return f.message;
		}
		return null;
	}

	function testDefaults() {
		var s = Config.parse('{"hxml": "test.hxml"}');
		Assert.equals("test.hxml", s.hxml);
		Assert.same(["src/**/*.hx"], s.mutate);
		Assert.equals(5000.0, s.timeoutMS);
		Assert.equals(1.5, s.timeoutFactor);
		Assert.equals(5.0, s.dryRunTimeoutMinutes);
		Assert.isNull(s.breakAt);
		Assert.equals("reports", s.reportDir);
	}

	/** `prepare` and `env` (projects.md). **/
	function testPrepareAndEnv() {
		var s = Config.parse('{"hxml": "t.hxml"}');
		Assert.isNull(s.prepare);
		Assert.isFalse(s.env.keys().hasNext());
		s = Config.parse('{"hxml": "t.hxml", "prepare": ["haxe", "--run", "Make"], "env": {"SDL_VIDEODRIVER": "dummy", "EMPTY": ""}}');
		Assert.same(["haxe", "--run", "Make"], s.prepare);
		Assert.equals("dummy", s.env.get("SDL_VIDEODRIVER"));
		Assert.equals("", s.env.get("EMPTY"));
		for (bad in ['"prepare": []', '"prepare": "make"', '"prepare": [1]', '"prepare": [""]'])
			Assert.stringContains('field "prepare" must be a command', fails('{"hxml": "t.hxml", ' + bad + '}'));
		for (bad in ['"env": []', '"env": {"A": 1}', '"env": {"A=B": "x"}', '"env": "A=1"'])
			Assert.stringContains('field "env" must be an object of environment variables', fails('{"hxml": "t.hxml", ' + bad + '}'));
	}

	function testCoverageAnalysis() {
		Assert.equals("perTest", Config.parse('{"hxml": "t.hxml"}').coverageAnalysis);
		for (v in ["off", "all", "perTest"])
			Assert.equals(v, Config.parse('{"hxml": "t.hxml", "coverageAnalysis": "$v"}').coverageAnalysis);
		var message = 'hxmutate.json: field "coverageAnalysis" must be "off", "all" or "perTest"';
		Assert.equals(message, fails('{"hxml": "t.hxml", "coverageAnalysis": "some"}'));
		Assert.equals(message, fails('{"hxml": "t.hxml", "coverageAnalysis": true}'));
	}

	function testDir() {
		Assert.equals(".", Config.parse('{"hxml": "t.hxml"}').dir);
		Assert.equals("test", Config.parse('{"hxml": "t.hxml", "dir": "test/"}').dir);
		Assert.equals('hxmutate.json: field "dir" must be a folder path', fails('{"hxml": "t.hxml", "dir": 3}'));
	}

	function testRun() {
		Assert.isNull(Config.parse('{"hxml": "t.hxml"}').run);
		Assert.same(["neko", "bin/t.n"], Config.parse('{"hxml": "t.hxml", "run": ["neko", "bin/t.n"]}').run);
		Assert.equals('hxmutate.json: field "run" must be a command: a list of strings, the program first', fails('{"hxml": "t.hxml", "run": "neko x"}'));
		Assert.equals('hxmutate.json: field "run" must be a command: a list of strings, the program first', fails('{"hxml": "t.hxml", "run": []}'));
	}

	function testEveryField() {
		var s = Config.parse('{"hxml": "a.hxml", "mutate": ["lib/**/*.hx"], "timeoutMS": 100, "timeoutFactor": 2, "dryRunTimeoutMinutes": 12.5, "thresholds": {"break": 75}, "reportDir": "out/r/"}');
		Assert.same(["lib/**/*.hx"], s.mutate);
		Assert.equals(100.0, s.timeoutMS);
		Assert.equals(2.0, s.timeoutFactor);
		Assert.equals(12.5, s.dryRunTimeoutMinutes);
		Assert.equals(75.0, s.breakAt);
		Assert.equals("out/r", s.reportDir);
	}

	function testTests() {
		Assert.same([], Config.parse('{"hxml": "t.hxml"}').tests);
		Assert.same(["math.*", "!math.Matrix4Test.*"], Config.parse('{"hxml": "t.hxml", "tests": ["math.*", "!math.Matrix4Test.*"]}').tests);
		Assert.equals('hxmutate.json: field "tests" must be a list of test name patterns', fails('{"hxml": "t.hxml", "tests": "math.*"}'));
		Assert.equals('hxmutate.json: field "tests" must be a list of test name patterns', fails('{"hxml": "t.hxml", "tests": [""]}'));
	}

	function testTestSelection() {
		var d = Config.parse('{"hxml": "t.hxml"}');
		Assert.equals("class", d.testSelection);
		Assert.isFalse(d.ignoreStatic);
		var s = Config.parse('{"hxml": "t.hxml", "testSelection": "method", "ignoreStatic": true}');
		Assert.equals("method", s.testSelection);
		Assert.isTrue(s.ignoreStatic);
		Assert.equals('hxmutate.json: field "testSelection" must be "class" or "method"', fails('{"hxml": "t.hxml", "testSelection": "file"}'));
		Assert.equals('hxmutate.json: field "ignoreStatic" must be true or false', fails('{"hxml": "t.hxml", "ignoreStatic": "yes"}'));
	}

	function testExcludeSaysHowToLeaveFilesOut() {
		Assert.equals('hxmutate.json: unknown field "exclude". To leave files out, start a pattern in mutate with !, such as "!src/ui/Scroller.hx"', fails('{"hxml": "t.hxml", "exclude": ["src/ui/Scroller.hx"]}'));
	}

	function testErrorsNameTheFileAndField() {
		Assert.equals('hxmutate.json: one of the fields "hxml", "lime" and "builds" is required', fails('{}'));
		Assert.equals('hxmutate.json: unknown field "timeout"', fails('{"hxml": "t.hxml", "timeout": 1}'));
		Assert.equals('hxmutate.json: unknown field "thresholds.high"', fails('{"hxml": "t.hxml", "thresholds": {"high": 80}}'));
		Assert.equals('hxmutate.json: field "thresholds.break" must be a number from 0 to 100', fails('{"hxml": "t.hxml", "thresholds": {"break": 101}}'));
		Assert.equals('hxmutate.json: field "timeoutMS" must be a number 0 or more', fails('{"hxml": "t.hxml", "timeoutMS": -1}'));
		Assert.equals('hxmutate.json: field "timeoutMS" must be a number 0 or more', fails('{"hxml": "t.hxml", "timeoutMS": "5"}'));
		Assert.equals('hxmutate.json: field "dryRunTimeoutMinutes" must be a number 0 or more', fails('{"hxml": "t.hxml", "dryRunTimeoutMinutes": -1}'));
		Assert.equals('hxmutate.json: field "dryRunTimeoutMinutes" must be more than 0', fails('{"hxml": "t.hxml", "dryRunTimeoutMinutes": 0}'));
		Assert.equals('hxmutate.json: field "mutate" must be a list of glob patterns', fails('{"hxml": "t.hxml", "mutate": "src"}'));
		Assert.equals('hxmutate.json: must be a JSON object', fails('[1]'));
		Assert.stringContains('hxmutate.json: not valid JSON', fails('{"hxml": '));
	}

	function testExcludedMutations() {
		Assert.same([], Config.parse('{"hxml": "t.hxml"}').excludedMutators);
		Assert.same(["UnaryOperator", "BlockStatement"], Config.parse('{"hxml": "t.hxml", "mutator": {"excludedMutations": ["UnaryOperator", "BlockStatement"]}}').excludedMutators);
	}

	function testIncludedMutations() {
		Assert.same([], Config.parse('{"hxml": "t.hxml"}').includedMutators);
		Assert.same(["ArithmeticOperator"], Config.parse('{"hxml": "t.hxml", "mutator": {"includedMutations": ["ArithmeticOperator"]}}').includedMutators);
		Assert.raises(() -> Config.parse('{"hxml": "t.hxml", "mutator": {"includedMutations": ["Nope"]}}'), hxmutate.Failure);
		Assert.raises(() -> Config.parse('{"hxml": "t.hxml", "mutator": {"includedMutations": ["ArithmeticOperator"], "excludedMutations": ["ArithmeticOperator"]}}'), hxmutate.Failure);
	}

	/** StringLiteral is a mutator: both lists take its name, and a name in both is an error. **/
	function testStringLiteralIsAMutatorNameForBothLists() {
		Assert.same(["StringLiteral"], Config.parse('{"hxml": "t.hxml", "mutator": {"includedMutations": ["StringLiteral"]}}').includedMutators);
		Assert.same(["StringLiteral"], Config.parse('{"hxml": "t.hxml", "mutator": {"excludedMutations": ["StringLiteral"]}}').excludedMutators);
		Assert.raises(() -> Config.parse('{"hxml": "t.hxml", "mutator": {"includedMutations": ["StringLiteral"], "excludedMutations": ["StringLiteral"]}}'), hxmutate.Failure);
	}

	function testExcludedMutationsErrors() {
		var names = "EqualityOperator, LogicalOperator, ConditionalExpression, BooleanLiteral, ArithmeticOperator, UnaryOperator, UpdateOperator, AssignmentOperator, BlockStatement, StringLiteral";
		Assert.equals('hxmutate.json: field "mutator.excludedMutations" names "Nope", which isn\'t a mutator: they are $names', fails('{"hxml": "t.hxml", "mutator": {"excludedMutations": ["Nope"]}}'));
		Assert.equals('hxmutate.json: field "mutator.includedMutations" names "Nope", which isn\'t a mutator: they are $names', fails('{"hxml": "t.hxml", "mutator": {"includedMutations": ["Nope"]}}'));
		Assert.equals('hxmutate.json: unknown field "mutator.only"', fails('{"hxml": "t.hxml", "mutator": {"only": []}}'));
		Assert.equals('hxmutate.json: field "mutator.excludedMutations" must be a list of mutator names', fails('{"hxml": "t.hxml", "mutator": {"excludedMutations": "UnaryOperator"}}'));
		Assert.equals('hxmutate.json: field "mutator" must be an object', fails('{"hxml": "t.hxml", "mutator": []}'));
	}

	function testLime() {
		var s = Config.parse('{"lime": {"target": "neko"}}');
		Assert.isNull(s.hxml);
		Assert.equals("neko", s.lime.target);
		Assert.same([], s.lime.args);
		Assert.isNull(s.lime.project);
		var s = Config.parse('{"lime": {"target": "neko", "args": ["-release", "-Dname=value"], "project": "tests/project.xml"}, "dir": "tests/unit"}');
		Assert.same(["-release", "-Dname=value"], s.lime.args);
		Assert.equals("tests/project.xml", s.lime.project);
		Assert.isNull(Config.parse('{"hxml": "t.hxml"}').lime);
		// `run` goes with either
		Assert.same(["xvfb-run", "-a", "bin/App"], Config.parse('{"lime": {"target": "neko"}, "run": ["xvfb-run", "-a", "bin/App"]}').run);
	}

	function testHtml5IsALimeTargetAndTheBrowserNamesAProgram() {
		Assert.equals("html5", Config.parse('{"lime": {"target": "html5"}}').lime.target);
		Assert.isNull(Config.parse('{"lime": {"target": "html5"}}').browser);
		Assert.equals("chromium", Config.parse('{"lime": {"target": "html5"}, "browser": "chromium"}').browser);
		Assert.equals('hxmutate.json: field "browser" must be the name or path of a browser program', fails('{"lime": {"target": "html5"}, "browser": 3}'));
		Assert.equals('hxmutate.json: field "browser" must be the name or path of a browser program', fails('{"lime": {"target": "html5"}, "browser": ""}'));
	}

	/** `page`: where a `-js` build's page is, relative to `dir`; for an hxml, in each build with `builds`. **/
	function testPage() {
		Assert.isNull(Config.parse('{"hxml": "t.hxml"}').page);
		Assert.equals("bin/index.html", Config.parse('{"hxml": "t.hxml", "page": "bin/index.html"}').page);
		var b = Config.parse('{"builds": [{"name": "a", "hxml": "a.hxml", "page": "www/index.html"}, {"name": "b", "hxml": "b.hxml"}]}').builds;
		Assert.equals("www/index.html", b[0].page);
		Assert.isNull(b[1].page);
		var many = Config.expand(Config.parse('{"builds": [{"name": "a", "hxml": "a.hxml", "page": "www/index.html"}, {"name": "b", "hxml": "b.hxml"}]}'));
		Assert.equals("www/index.html", many[0].cfg.page);
		Assert.isNull(many[1].cfg.page);
		for (bad in ['""', '3', '"/abs/index.html"', '"../index.html"', '"a/../../index.html"'])
			Assert.stringContains('field "page" must be the path of an HTML page inside the build', fails('{"hxml": "t.hxml", "page": $bad}'));
		Assert.stringContains('field "builds[1].page" must be the path', fails('{"builds": [{"name": "a", "hxml": "a.hxml"}, {"name": "b", "hxml": "b.hxml", "page": ""}]}'));
		Assert.stringContains('"page" goes in each build', fails('{"page": "x.html", "builds": [{"name": "a", "hxml": "a.hxml"}]}'));
		Assert.equals('hxmutate.json: field "page" goes with "hxml": a Lime project with target html5 opens its own page', fails('{"lime": {"target": "html5"}, "page": "index.html"}'));
		Assert.stringContains('field "builds[0].page" goes with "hxml"', fails('{"builds": [{"name": "a", "lime": {"target": "html5"}, "page": "index.html"}]}'));
		Assert.stringContains('the fields "page" and "run" can\'t both be set', fails('{"hxml": "t.hxml", "page": "x.html", "run": ["node", "t.js"]}'));
		Assert.stringContains('the fields "builds[0].page" and "builds[0].run" can\'t both be set', fails('{"builds": [{"name": "a", "hxml": "a.hxml", "page": "x.html", "run": ["node", "t.js"]}]}'));
	}

	function testLimeErrors() {
		Assert.equals('hxmutate.json: the fields "hxml" and "lime" can\'t both be set: use one', fails('{"hxml": "t.hxml", "lime": {"target": "neko"}}'));
		Assert.equals('hxmutate.json: field "lime" must be an object with a "target"', fails('{"lime": "neko"}'));
		Assert.equals('hxmutate.json: field "lime.target" is required', fails('{"lime": {}}'));
		Assert.equals('hxmutate.json: field "lime.target" is "hl", which hxmutate doesn\'t support: it supports neko, windows, linux, mac, html5', fails('{"lime": {"target": "hl"}}'));
		Assert.equals('hxmutate.json: field "lime.target" must be a Lime target: neko, windows, linux, mac, html5', fails('{"lime": {"target": 3}}'));
		Assert.equals('hxmutate.json: unknown field "lime.flags"', fails('{"lime": {"target": "neko", "flags": []}}'));
		Assert.equals('hxmutate.json: field "lime.args" must be a list of strings', fails('{"lime": {"target": "neko", "args": "-release"}}'));
		Assert.equals('hxmutate.json: field "lime.args" must be a list of strings', fails('{"lime": {"target": "neko", "args": [1]}}'));
		Assert.equals('hxmutate.json: field "lime.project" must be the path of a project file', fails('{"lime": {"target": "neko", "project": ""}}'));
	}

	function testLimeProjectMustExist() {
		try {
			Config.load("fixtures/config/lime-no-project");
			Assert.fail("expected a Failure");
		} catch (f:Failure) {
			Assert.equals('hxmutate.json: field "lime.project" names missing.xml, which doesn\'t exist', f.message);
		}
	}

	function testLoad() {
		try {
			Config.load("fixtures/no-such-project");
			Assert.fail("expected a Failure");
		} catch (f:Failure) {
			Assert.stringContains("hxmutate.json: not found", f.message);
		}
	}
}
