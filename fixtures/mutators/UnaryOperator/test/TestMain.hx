class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Signs.flip(3) == -3);
		check(Signs.bits(5) == -6);
		check(Signs.floor() == -1);
		check(Signs.low() == -4);
		check(Signs.marked() == 6);
	}
}
