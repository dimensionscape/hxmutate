package coverage;

import utest.Assert;

using StringTools;

/**
	Tests that start threads (`hxmutate.md`, "Mutant switching": with no mutant active the build behaves as the unmutated
	source, recording coverage included). Several threads reach the same guards at once, as Lime's promise and future tests do.
**/
class TestThreads extends FixtureTest {
	/** The baseline runs the tests with coverage on (`perTest` is the default): it must pass, and every mutant is reached. **/
	function testThreadsThatReachGuardsTogetherDoNotBreakTheBaseline() {
		Assert.equals(0, run("coverage/threads"), err.join("\n"));
		Assert.same([], err);
		var line = out.filter(s -> s.startsWith("hxmutate: ") && s.indexOf(" compile errors") > 0)[0];
		Assert.notNull(line);
		Assert.stringContains(", 0 no coverage, ", line);
	}
}
