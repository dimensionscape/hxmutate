package baseline;

import utest.Assert;

using StringTools;

/** The run of the tests with no mutant active. **/
class TestBaseline extends FixtureTest {
	function testFailingBaseline() {
		Assert.equals(2, run("baseline/failing"));
		Assert.equals(1, err.length);
		Assert.isTrue(err[0].startsWith("hxmutate: error: the tests fail with no mutant active; they must pass before mutation testing."));
	}

	/** The tests sleep for longer than `dryRunTimeoutMinutes` (0.02 minutes, 1.2 seconds): the run stops with an error that names the setting. **/
	function testBaselineThatRunsTooLong() {
		Assert.equals(2, run("baseline/hanging"));
		Assert.equals(1, err.length);
		Assert.equals("hxmutate: error: the tests ran for more than 0.02 minutes with no mutant active (dryRunTimeoutMinutes)", err[0]);
	}
}
