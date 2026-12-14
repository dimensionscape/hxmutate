class TestMain {
	static function main() {
		// `weak` is not tested, so its mutants survive.
		if (!Calc.isAdult(18) || Calc.isAdult(17))
			Sys.exit(1);
		if (!Calc.both(true, true) || Calc.both(true, false) || Calc.both(false, true))
			Sys.exit(1);
		if (!Calc.same(2, 2) || Calc.same(2, 3))
			Sys.exit(1);
		if (Calc.pick(true, 3) != 3 || Calc.pick(false, 3) != -3)
			Sys.exit(1);
	}
}
