package reading;

import utest.Assert;

using StringTools;

/** A mutant whose new code has several lines (`n -= switch ...`) is one line of the output, whatever its status, as it is in `--list` and `survivors.txt`. **/
class TestLines extends FixtureTest {
	function testAResultIsOneLine() {
		Assert.equals(0, run("reading/lines"), err.join("\n"));
		for (status in ["Killed", "CompileError", "hxmutate: alone: Timeout"])
			Assert.isTrue(Lambda.exists(out, l -> l.indexOf(status + " ") >= 0 && l.indexOf("switch (") > 0 && l.endsWith("}")), status + ":\n" + out.join("\n"));
		for (line in out)
			Assert.equals(-1, line.indexOf("\n"), line);
	}
}
