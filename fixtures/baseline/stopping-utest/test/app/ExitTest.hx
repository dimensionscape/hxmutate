package app;

/** Ends the program in the middle of the test: the message names this test. **/
class ExitTest extends utest.Test {
	function testExit() {
		Sys.exit(3);
	}
}
