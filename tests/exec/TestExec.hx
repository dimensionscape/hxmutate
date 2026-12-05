package exec;

import hxmutate.Failure;
import hxmutate.runner.Exec;
import utest.Assert;

using StringTools;

class TestExec extends utest.Test {
	function testRunsAProgramAndReadsItsOutput() {
		var r = Exec.run("haxe", ["--version"]);
		Assert.equals(0, r.code);
		Assert.isFalse(r.timedOut);
		Assert.notEquals("", (r.stdout + r.stderr).trim());
	}

	function testAProgramThatCantStartIsAFailure() {
		try {
			Exec.run("hxmutate-no-such-program", []);
			Assert.fail("expected a Failure");
		} catch (f:Failure) {
			Assert.stringContains("can't start hxmutate-no-such-program", f.message);
		}
	}
}
