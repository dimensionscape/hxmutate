import utest.Assert;

/** Passes in the round, and fails or ends the program in the runs `out/mode` names, with a mutant or without. Nothing here depends on a mutant. **/
class LoadTest extends utest.Test {
	public static var run = 0;

	static var copy = 0;

	/**
		Fails with `fail`, and with `die` ends the program: alone in its class's run, no test has finished then. With no
		mutant it is `together` and `quit`, by the number of the copy: 1 in the load round, 2 in the round of its class.
	**/
	function testLoad() {
		Size.both(false, false);
		Size.same(2, 2);
		run = Marks.mark("load");
		copy = Marks.copy("load");
		if (Marks.on("die", run) || Marks.on("quit", copy))
			Sys.exit(3);
		Assert.isFalse(Marks.on("fail", run) || Marks.on("together", copy));
	}

	/** Fails with `other`, and with `exit` (`leave` with no mutant) ends the program, after a test that passed. **/
	@:depends(testLoad)
	function testOther() {
		if (Marks.on("exit", run) || Marks.on("leave", copy))
			Sys.exit(3);
		Assert.isFalse(Marks.on("other", run));
	}
}
