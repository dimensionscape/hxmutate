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
}
