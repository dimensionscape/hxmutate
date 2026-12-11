class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Totals.add(2, 3) == 5);
		check(Totals.take(5, 2) == 3);
		check(Totals.scale(2, 3) == 6);
		check(Totals.share(8, 2) == 4);
		check(Totals.rest(7, 4) == 3);
		check(Totals.shiftLeft(3) == 6);
		check(Totals.shiftRight(8) == 4);
		check(Totals.mask(6) == 2);
		check(Totals.set(1) == 5);
		check(Totals.suffix("a") == "a!");
		check(Totals.flip(2) == -2);
		check(Totals.same(2) == 2);
		check(Totals.unit(2) == 2);
	}
}
