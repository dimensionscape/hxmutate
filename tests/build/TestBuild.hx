package build;

import utest.Assert;

/** Building with every mutant, and what is left out when the compiler refuses some. **/
class TestBuild extends FixtureTest {
	function testCompileErrorsDontStopTheRun() {
		Assert.equals(0, run("build/compile-errors"));
		Assert.equals("hxmutate: 3 mutants, 1 killed, 0 timeout, 0 survived, 2 compile errors", out[out.length - 3]);
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
		var mutants:Array<Dynamic> = Reflect.field(report("build/compile-errors").files, "src/Dist.hx").mutants;
		Assert.same(["CompileError", "CompileError", "Killed"], [for (m in mutants) m.status]);
		Assert.equals("Cannot compare Meters and Meters", mutants[0].statusReason);
	}
}
