package jsnode;

import hxmutate.runner.Hxml;
import utest.Assert;

/** What the hxml says about JS (targets.md, "JS on Node"). **/
class TestHxml extends utest.Test {
	function plan(text:String) {
		return Hxml.analyse(Hxml.parse(text, "test.hxml"));
	}

	function testJsBuildKeepsCmdLinesAside() {
		var p = plan("-main A\n-lib utest\n-js bin/t.js\n--cmd node bin/t.js\n-cmd echo done");
		Assert.equals("js", p.kind);
		Assert.equals("bin/t.js", p.out);
		Assert.same(["node bin/t.js", "echo done"], p.cmds);
		Assert.equals("-main A\n-lib utest\n-js bin/t.js\n", p.build);
	}

	function testLongOptionToo() {
		Assert.equals("t.js", plan("--js t.js").out);
	}

	function testAnotherTargetInTheSameBuildIsRefused() {
		var message = null;
		try {
			plan("-js t.js\n-neko t.n");
		} catch (f:hxmutate.Failure) {
			message = f.message;
		}
		Assert.stringContains("-js and -neko in one build", message);
	}
}
