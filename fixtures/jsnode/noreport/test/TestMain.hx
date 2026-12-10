import utest.Assert;

/** utest's `Runner` with no report: utest doesn't end the program, so the failing test must still give a status. **/
class TestMain extends utest.Test {
	static function main() {
		var runner = new utest.Runner();
		runner.addCase(new TestMain());
		runner.run();
	}

	function testFails() {
		Assert.isTrue(Parity.isEven(3));
	}
}
