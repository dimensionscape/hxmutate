package selection;

import hxmutate.rt.TestPick;
import utest.Assert;

/** Which test names a list of patterns picks. **/
class TestPatterns extends utest.Test {
	function testStarStandsForAnyCharacters() {
		Assert.isTrue(TestPick.matches("math.Vector2Test.*", "math.Vector2Test.testAdd"));
		Assert.isTrue(TestPick.matches("*.testAdd", "math.Vector2Test.testAdd"));
		Assert.isTrue(TestPick.matches("math.*Test.test*", "math.Vector2Test.testAdd"));
		Assert.isTrue(TestPick.matches("*", ""));
		Assert.isTrue(TestPick.matches("a*b*c", "abc"));
		Assert.isTrue(TestPick.matches("a*b*c", "aXXbYYc"));
	}

	function testWithoutAStarTheWholeNameMatches() {
		Assert.isTrue(TestPick.matches("math.Vector2Test.testAdd", "math.Vector2Test.testAdd"));
		Assert.isFalse(TestPick.matches("math.Vector2Test.testAdd", "math.Vector2Test.testAdd2"));
		Assert.isFalse(TestPick.matches("math.Vector2Test", "math.Vector2Test.testAdd"));
		Assert.isFalse(TestPick.matches("Vector2Test.*", "math.Vector2Test.testAdd"));
		Assert.isFalse(TestPick.matches("a*b*c", "aXXbYY"));
		Assert.isFalse(TestPick.matches("", "a"));
	}

	function testAClassPatternDoesNotTakeAClassWithTheSamePrefix() {
		Assert.isFalse(TestPick.matches("math.Vector2Test.*", "math.Vector2TestMore.testAdd"));
	}

	function testPatternsAreReadInOrder() {
		var list = ["math.*", "!math.Matrix4Test.*", "utils.BytesTest.testOne"];
		Assert.isTrue(TestPick.selects(list, "math.Vector2Test.testAdd"));
		Assert.isFalse(TestPick.selects(list, "math.Matrix4Test.testAdd"));
		Assert.isTrue(TestPick.selects(list, "utils.BytesTest.testOne"));
		Assert.isFalse(TestPick.selects(list, "utils.BytesTest.testTwo"));
		Assert.isTrue(TestPick.selects(["!math.*", "math.A.b"], "math.A.b"));
		Assert.isFalse(TestPick.selects([], "math.A.b"));
	}

	function testAListIsReadOnceForManyNames() {
		var pick = new TestPick(["math.Vector2Test.testAdd", "utils.*", "!utils.BytesTest.testTwo", "*.test*Slow", "!utils.BytesTest.testSlow"]);
		var names = ["math.Vector2Test.testAdd", "math.Vector2Test.testAdd2", "utils.BytesTest.testOne", "utils.BytesTest.testTwo", "math.A.testVerySlow", "utils.BytesTest.testSlow", "util"];
		Assert.same(["math.Vector2Test.testAdd", "utils.BytesTest.testOne", "math.A.testVerySlow"], names.filter(pick.has));
		Assert.isFalse(new TestPick([]).has("math.A.b"));
	}

	function testAListOfOnlyExclusionsTakesThemOutOfAllTheTests() {
		var list = ["!media.OpenALTest.*", "!*.testSlow"];
		Assert.isTrue(TestPick.selects(list, "math.Vector2Test.testAdd"));
		Assert.isFalse(TestPick.selects(list, "media.OpenALTest.testPlay"));
		Assert.isFalse(TestPick.selects(list, "math.Vector2Test.testSlow"));
		// One pattern that picks, wherever it is, and the list picks only what it names.
		Assert.isFalse(TestPick.selects(["!media.*", "math.*"], "utils.BytesTest.testOne"));
	}
}
