package baseline;

import utest.Assert;

using StringTools;

/** The run of the tests with no mutant active. **/
class TestBaseline extends FixtureTest {
	/** A program judged by its exit status alone: the message gives the status, then the last lines it printed (hxmutate.md, Baseline). **/
	function testFailingBaseline() {
		Assert.equals(2, run("baseline/failing"));
		Assert.equals(1, err.length);
		var lines = err[0].split("\n");
		Assert.equals("hxmutate: error: the tests fail with no mutant active (exit status 1); they must pass before mutation testing.", lines[0]);
		Assert.isTrue(lines.indexOf("a test failed on purpose") > 0, err[0]);
	}

	/** With utest, the message names the tests that failed: the first ten to fail (in the order utest runs them), and how many in all. **/
	function testFailingBaselineNamesTheTestsThatFailed() {
		Assert.equals(2, run("baseline/failing-utest"));
		Assert.equals(1, err.length);
		var head = ~/^hxmutate: error: the tests fail with no mutant active \(exit status 1, 11 tests failed: (.*) and 1 more\); they must pass before mutation testing\.$/;
		Assert.isTrue(head.match(err[0].split("\n")[0]), err[0]);
		var named = head.matched(1).split(", ");
		Assert.equals(10, named.length);
		var failing = [for (i in 1...12) "app.MathTest.test" + (i < 10 ? "0" : "") + i];
		for (n in named)
			Assert.contains(n, failing);
		Assert.equals(-1, named.indexOf("app.MathTest.testOk"));
	}

	/** utest exits with status 1 for a warning, though every test passed: the message says no test failed. **/
	function testFailingBaselineWithNoFailedTestSaysSo() {
		Assert.equals(2, run("baseline/warning-utest"));
		Assert.equals(1, err.length);
		Assert.equals("hxmutate: error: the tests fail with no mutant active (exit status 1, no test failed); they must pass before mutation testing.",
			err[0].split("\n")[0]);
	}

	/** The program ended in the middle of a test: the message names that test. **/
	function testFailingBaselineNamesTheTestItStoppedIn() {
		Assert.equals(2, run("baseline/stopping-utest"));
		Assert.equals(1, err.length);
		Assert.equals("hxmutate: error: the tests fail with no mutant active (exit status 3, stopped in app.ExitTest.testExit); they must pass before mutation testing.",
			err[0].split("\n")[0]);
	}

	/** The tests sleep for longer than `dryRunTimeoutMinutes` (0.02 minutes, 1.2 seconds): the run stops with an error that names the setting. **/
	function testBaselineThatRunsTooLong() {
		Assert.equals(2, run("baseline/hanging"));
		Assert.equals(1, err.length);
		Assert.equals("hxmutate: error: the tests ran for more than 0.02 minutes with no mutant active (dryRunTimeoutMinutes)", err[0]);
	}

	/** With utest, the message also names the last test that started (hxmutate.md, Baseline), so the user knows which one hung. **/
	function testBaselineThatRunsTooLongNamesTheLastTestToStart() {
		Assert.equals(2, run("baseline/hanging-utest"));
		Assert.equals(1, err.length);
		Assert.equals("hxmutate: error: the tests ran for more than 0.1 minutes with no mutant active (dryRunTimeoutMinutes); the last test to start was app.FutureTest.testWaitForAll", err[0]);
	}
}
