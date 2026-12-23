import utest.Assert;

/** Reaches every mutant, and fails only when copies of the unmutated tests run at once: the round names it. **/
class RoundTest extends utest.Test {
	function testRound() {
		Size.both(false, false);
		Size.same(2, 2);
		Marks.mark("round");
		Assert.isFalse(Marks.inTheRound() && Marks.word() != "quiet");
	}
}
