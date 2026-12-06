class TestMain {
	static function main() {
		var cases:Array<utest.ITest> = [new BaseTest()];
		// Only the unmutated run adds this case: a mutant's run, told to run just it, runs no test.
		var mutant = Sys.getEnv("HXMUTATE_ACTIVE");
		if (mutant == null || mutant == "")
			cases.push(new GateTest());
		utest.UTest.run(cases);
	}
}
