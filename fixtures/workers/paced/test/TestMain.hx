/** A run with a mutant active takes a second, so the estimate has a known pace to follow. The baseline is quick. **/
class TestMain {
	static function main() {
		var active = Sys.getEnv("HXMUTATE_ACTIVE");
		if (active != null && active != "" && active != "none")
			Sys.sleep(1);
		utest.UTest.run([new CalcTest(), new WordsTest(), new TableTest()]);
	}
}
