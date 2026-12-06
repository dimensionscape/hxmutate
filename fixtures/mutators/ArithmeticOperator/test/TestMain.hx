class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Sums.area(3, 4) == 12);
		check(Sums.sum(2, 3) == 5);
		check(Sums.gap(5, 2) == 3);
		check(Sums.half(8, 2) == 4.0);
		check(Sums.rest(7, 4) == 3);
		check(Sums.scaled(2) == 12);
		check(Sums.tag(1) == "id-1");
		check(Sums.text(1) == "id-1");
		check(Sums.label("a", 1) == "a1");
		check(Sums.size() == 6);
		check(Sums.suffix(1) == "1.txt");
		check(Sums.marked() == 6);
	}
}
