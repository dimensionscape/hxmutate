import utest.Assert;

/** Five tests reach the mutant. With it active, each says so in a log, and the third to run is the first that fails. **/
class FlagTest extends utest.Test {
	/** The number of tests that have run, this one included, when a mutant is active; else 0. **/
	function ran():Int {
		var log = Sys.getEnv("HXMUTATE_FIXTURE_LOG");
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		if (log == null || log == "" || active == null || active == "")
			return 0;
		var out = sys.io.File.append(log);
		out.writeString("x
");
		out.close();
		return sys.io.File.getContent(log).split("
").length - 1;
	}

	function check() {
		var n = ran();
		Assert.isTrue(Flag.on() || n < 3);
	}

	function test1() {
		check();
	}

	function test2() {
		check();
	}

	function test3() {
		check();
	}

	function test4() {
		check();
	}

	function test5() {
		check();
	}
}
