class TestMain {
	static function main() {
		if (!Calc.isAdult(18) || Calc.isAdult(17) || !Macro.big(101) || Macro.big(100))
			Sys.exit(1);
	}
}
