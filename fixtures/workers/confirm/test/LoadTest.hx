import utest.Assert;

/** Passes in the round, and fails or crashes in the runs `out/mode` names. Nothing here depends on a mutant. **/
class LoadTest extends utest.Test {
	static var run = 0;

	function testLoad() {
		Size.both(false, false);
		Size.same(2, 2);
		run = Marks.mark("load");
		Assert.isFalse(Marks.on("fail", run) || Marks.on("quiet", run) || Marks.on("other", run));
	}

	/** With `other:1`, `testLoad` fails in run 1 and this test in run 2. With `exit:1`, run 1 crashes here, after a test that passed: a run that ran no test is no verdict. **/
	@:depends(testLoad)
	function testOther() {
		if (Marks.on("exit", run))
			Sys.exit(3);
		Assert.isFalse(Marks.word() == "other" && run == 2);
	}
}
