package app;

class FutureTest extends utest.Test {
	/** Never ends in time: the baseline stops it, and the message names this test. **/
	function testWaitForAll() {
		Sys.sleep(120);
	}
}
