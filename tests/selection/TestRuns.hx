package selection;

import utest.Assert;

using StringTools;

/** A whole run with test selection: what is printed, the statuses, and the runs that are never a verdict. **/
class TestRuns extends FixtureTest {
	function statuses(fixture:String):Array<String> {
		var out = [];
		var files = report(fixture).files;
		for (file in Reflect.fields(files)) {
			var mutants:Array<Dynamic> = Reflect.field(files, file).mutants;
			for (m in mutants)
				out.push(file + " " + m.status);
		}
		out.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return out;
	}

	function testPerTestRunGivesTheStatusesOfEveryTest() {
		var v = Variant.make("selection/classes", "runs-classes", {});
		Assert.equals(0, run(v));
		Assert.same(["src/Calc.hx Killed", "src/Calc.hx Killed", "src/Calc.hx Killed", "src/Table.hx CompileError", "src/Table.hx Killed", "src/Table.hx Killed", "src/Table.hx Killed", "src/Words.hx Killed", "src/Words.hx Killed", "src/Words.hx Survived"], statuses(v));
	}

	function testMutantsReachedOnlyOutsideTestsAreCountedBeforeTheyRun() {
		var v = Variant.make("selection/classes", "runs-outside", {});
		run(v);
		var at = out.indexOf("hxmutate: 3 mutants are reached only outside tests: each runs every test");
		Assert.isTrue(at >= 0);
		Assert.isTrue(out[at + 1].startsWith("hxmutate: ") && out[at + 1].contains("to run"), out[at + 1]);
		Assert.isTrue(out.indexOf(out.filter(l -> l.startsWith("[1/"))[0]) > at);
	}

	function testIgnoreStaticLeavesThemOutOfTheScore() {
		var v = Variant.make("selection/classes", "runs-ignore", {ignoreStatic: true});
		run(v);
		Assert.contains("hxmutate: 3 mutants are reached only outside tests: they are ignored (ignoreStatic)", out);
		var r = report(v);
		// The `i / i` mutant doesn't type-check: it is a CompileError, not left out for being reached outside tests.
		var ignored:Array<Dynamic> = [for (m in (Reflect.field(r.files, "src/Table.hx").mutants : Array<Dynamic>)) if (m.status == "Ignored") m];
		Assert.equals(3, ignored.length);
		for (m in ignored) {
			Assert.equals("Ignored", m.status);
			Assert.equals("reached only outside tests (ignoreStatic)", m.statusReason);
		}
		// Calc 3 killed, Words 2 killed and 1 survived count; the other 3 are left out: 5 of 6.
		Assert.isTrue(out.filter(l -> l.startsWith("mutation score: 83.3%")).length == 1);
	}

	function testARunThatTestsNothingIsRunAgainWithEveryTest() {
		var v = Variant.make("selection/nothing", "runs-nothing", {});
		run(v);
		Assert.same(["src/Gate.hx Survived", "src/Gate.hx Survived"], statuses(v));
	}

	function testAClassBringsItsDependencies() {
		var v = Variant.make("selection/depends", "runs-depends", {});
		run(v);
		Assert.same(["src/Child.hx Killed", "src/Child.hx Survived"], statuses(v));
	}

	function testWithNoFrameworkItWorksAsAll() {
		Assert.equals(0, run("runner/neko"));
		Assert.equals(1, out.filter(l -> l == 'hxmutate: no test framework found: coverageAnalysis is "all"').length);
	}

	function testNothingIsSaidWithTheFrameworkOrWithAnalysisOff() {
		var v = Variant.make("selection/classes", "runs-off", {coverageAnalysis: "off"});
		run(v);
		Assert.equals(0, out.filter(l -> l.indexOf("no test framework") >= 0 || l.indexOf("only outside tests") >= 0).length);
	}
}
