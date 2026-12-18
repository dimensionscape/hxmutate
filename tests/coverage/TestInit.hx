package coverage;

import utest.Assert;

using StringTools;

/**
	A mutant in a class's `__init__` (`hxmutate.md`, "Mutant switching": with no mutant active the build behaves as the
	unmutated source, recording coverage included). `__init__` runs before Haxe's own statics are ready, so recording
	may use nothing but `Sys`, files, arrays and strings.
**/
class TestInit extends FixtureTest {
	/** The baseline records coverage (`perTest` is the default) from inside `__init__`: it must pass, and the mutant is killed. **/
	function testAMutantInInitDoesNotBreakTheBaseline() {
		Assert.equals(0, run("coverage/init"), err.join("\n"));
		Assert.same([], err);
		var line = out.filter(s -> s.startsWith("hxmutate: ") && s.indexOf(" compile errors") > 0)[0];
		Assert.notNull(line);
		Assert.stringContains(" 0 survived, ", line);
	}
}
