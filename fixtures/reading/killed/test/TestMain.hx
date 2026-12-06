class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Calc.sign(0) == 0);
		check(Calc.sign(5) == 1);
		check(Calc.sign(-3) == -1);
	}
}
