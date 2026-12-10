/** No test framework: a test that fails throws, and Node exits with 1. **/
class TestMain {
	static function main() {
		check(Parity.isEven(4), "4 is even");
		check(!Parity.isEven(3), "3 is odd");
		check(Parity.positive(5), "5 is positive");
	}

	static function check(ok:Bool, what:String) {
		if (!ok)
			throw "failed: " + what;
	}
}
