package selection;

import hxmutate.runner.Config;
import hxmutate.runner.Selection;
import hxmutate.runner.Selection.Observed;
import utest.Assert;

/** Which tests each mutant runs, and how long that may take (`coverage.md`, "Test selection"). **/
class TestChoose extends utest.Test {
	/** `m1` is reached by two tests of one class and one of another; `m2` by `testAdd` only; `m3` and `m4` outside tests only and in one. **/
	function observed():Observed {
		return {
			tests: [
				{name: "math.Vector2Test.testAdd", seconds: 0.25, ids: ["m1", "m2", "m4"]},
				{name: "math.Vector2Test.testSub", seconds: 0.25, ids: ["m1"]},
				{name: "utils.BytesTest.testOne", seconds: 0.5, ids: ["m1"]},
				{name: "utils.BytesTest.testTwo", seconds: 1.0, ids: []}
			],
			outside: ["m3", "m4"],
			depends: new Map(),
			baselineSeconds: 2.3
		};
	}

	function testAClassIsRunWhole() {
		var c = Selection.choose(observed(), ["m1", "m2"], false, false);
		Assert.same(["math.Vector2Test.*", "utils.BytesTest.*"], c.get("m1").patterns);
		Assert.same(["math.Vector2Test.*"], c.get("m2").patterns);
		Assert.equals(2.0, c.get("m1").seconds);
		Assert.equals(0.5, c.get("m2").seconds);
		Assert.isFalse(c.get("m2").all);
	}

	function testAMethodIsRunAlone() {
		var c = Selection.choose(observed(), ["m1", "m2"], true, false);
		Assert.same(["math.Vector2Test.testAdd", "math.Vector2Test.testSub", "utils.BytesTest.testOne"], c.get("m1").patterns);
		Assert.same(["math.Vector2Test.testAdd"], c.get("m2").patterns);
		Assert.equals(1.0, c.get("m1").seconds);
		Assert.equals(0.25, c.get("m2").seconds);
		Assert.same(["math.Vector2Test.testAdd"], c.get("m2").reachedBy);
	}

	function testWhatNothingReachesHasNoChoice() {
		var c = Selection.choose(observed(), ["m1", "m5"], false, false);
		Assert.isFalse(c.exists("m5"));
	}

	function testReachedOnlyOutsideTestsRunsEveryTest() {
		var c = Selection.choose(observed(), ["m3"], false, false);
		Assert.isTrue(c.get("m3").all);
		Assert.isFalse(c.get("m3").ignored);
		Assert.equals(2.3, c.get("m3").seconds);
	}

	function testReachedInsideAndOutsideRunsOnlyTheTestsThatReachIt() {
		var c = Selection.choose(observed(), ["m4"], false, false);
		Assert.isFalse(c.get("m4").all);
		Assert.same(["math.Vector2Test.*"], c.get("m4").patterns);
	}

	function testIgnoreStaticIgnoresOnlyWhatIsReachedOutsideOnly() {
		var c = Selection.choose(observed(), ["m1", "m3", "m4"], false, true);
		Assert.isTrue(c.get("m3").ignored);
		Assert.isFalse(c.get("m1").ignored);
		Assert.isFalse(c.get("m4").ignored);
	}

	function testASelectedClassBringsItsDependencies() {
		var o = observed();
		o.depends.set("math.Vector2Test", ["utils.BytesTest"]);
		o.depends.set("utils.BytesTest", ["utils.BaseTest"]);
		var c = Selection.choose(o, ["m2"], false, false);
		Assert.same(["math.Vector2Test.*", "utils.BytesTest.*", "utils.BaseTest.*"], c.get("m2").patterns);
		// Vector2Test 0.5 and BytesTest 1.5; BaseTest ran no test, so it adds nothing.
		Assert.equals(2.0, c.get("m2").seconds);
		var m = Selection.choose(o, ["m2"], true, false);
		Assert.same(["math.Vector2Test.testAdd", "utils.BytesTest.*", "utils.BaseTest.*"], m.get("m2").patterns);
		Assert.equals(1.75, m.get("m2").seconds);
	}

	function testTheTimeoutIsWorkedOutFromTheTestsItRuns() {
		// The tests start in 0.3 seconds and the class took 0.1: (0.3 + 0.1) * 1.5 + 5 = 5.6.
		var o:Observed = {tests: [{name: "math.Vector2Test.testAdd", seconds: 0.1, ids: ["m"]}, {name: "Other.testOne", seconds: 0.9, ids: []}], outside: [], depends: new Map(), baselineSeconds: 1.3};
		var cfg = Config.parse('{"hxml": "t.hxml"}');
		var c = Selection.choose(o, ["m"], false, false).get("m");
		Assert.floatEquals(5.6, Selection.timeout(c, o, cfg), 0.0000001);
		// A run of every test is the baseline's time, as before.
		var all = {all: true, ignored: false, patterns: [], seconds: o.baselineSeconds, reachedBy: []};
		Assert.floatEquals(1.3 * 1.5 + 5, Selection.timeout(all, o, cfg), 0.0000001);
	}

	function testTheCountLine() {
		Assert.equals("hxmutate: 29 mutants are reached only outside tests: each runs every test", Selection.outsideLine(29, false));
		Assert.equals("hxmutate: 29 mutants are reached only outside tests: they are ignored (ignoreStatic)", Selection.outsideLine(29, true));
		Assert.equals("hxmutate: 1 mutant is reached only outside tests: it runs every test", Selection.outsideLine(1, false));
	}

	function testTheClassOfATest() {
		Assert.equals("math.Vector2Test", Selection.classOf("math.Vector2Test.testAdd"));
		Assert.equals("TestMain", Selection.classOf("TestMain.testEven"));
	}
}
