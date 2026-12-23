import utest.Assert;

/** Passes in the round, and fails or ends the program in the runs `out/mode` names. Nothing here depends on a mutant. **/
class LoadTest extends utest.Test {
	public static var run = 0;

	/** Fails with `fail`, and with `die` ends the program: alone in its class's run, no test has finished then. **/
	function testLoad() {
		Size.both(false, false);
		Size.same(2, 2);
		run = Marks.mark("load");
		if (Marks.on("die", run))
			Sys.exit(3);
		Assert.isFalse(Marks.on("fail", run));
	}

	/** Fails with `other`, and with `exit` ends the program, after a test that passed. **/
	@:depends(testLoad)
	function testOther() {
		if (Marks.on("exit", run))
			Sys.exit(3);
		Assert.isFalse(Marks.on("other", run));
	}
}
