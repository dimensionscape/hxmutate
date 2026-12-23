class TestMain {
	static function main() {
		var runner = new utest.Runner();
		runner.addCase(new RoundTest());
		runner.addCase(new LoadTest());
		// With `after`, every test has passed and the program still exits with an error.
		runner.onComplete.add(_ -> if (Marks.on("after", LoadTest.run)) Sys.exit(3));
		utest.ui.Report.create(runner);
		runner.run();
	}
}
