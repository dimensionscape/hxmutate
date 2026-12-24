import utest.Assert;

/** Reaches every mutant, and fails only when copies of the unmutated tests run at once: the round names it. With `crash` it ends the program there, and with `quiet` it passes. **/
class RoundTest extends utest.Test {
	function testRound() {
		Size.both(false, false);
		Size.same(2, 2);
		Marks.mark("round");
		Marks.copy("round");
		if (Marks.inTheRound() && Marks.has("crash"))
			Sys.exit(4);
		Assert.isFalse(Marks.inTheRound() && !Marks.has("quiet"));
	}
}
