class TestMain {
	static function main() {
		check(Calc.isAdult(18));
		check(!Calc.isAdult(17));
		check(Calc.isAdult(30));
		check(Calc.both(true, true));
		check(Calc.sign(5) == 1);
		check(Calc.sign(-3) == 0);
		check(Calc.halve(8) == 0);
		check(Calc.ready(true, false) == 0);
		check(Calc.notEmpty("a"));
		check(!Calc.notEmpty(""));
		Calc.flag();
		check(Calc.ignored(1, 1));
		check(Calc.on());
		check(Calc.bit(true) == 1);
		check(Calc.opt());
		check(Calc.Skipped.more(2, 1));
	}

	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}
}
