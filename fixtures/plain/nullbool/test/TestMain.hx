import utest.Assert;

/** What hxmutate changes in a build with no mutant active must be nothing, also for a Bool that is null. **/
class TestMain extends utest.Test {
	static function main() {
		utest.UTest.run([new TestMain()]);
	}

	function testNotOfANullBoolIsTrue() {
		Assert.equals(1, Flags.start());
		Assert.equals(0, Flags.start());
		Assert.isTrue(new Flags().unseen());
	}

	function testAndOfANullBoolIsFalse() {
		Assert.isFalse(new Flags().both(true));
	}

	function testOrOfANullBoolTakesTheOther() {
		Assert.isTrue(new Flags().either(true));
		Assert.isFalse(new Flags().either(false));
	}
}
