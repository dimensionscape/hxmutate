class TestMain {
	static function main() {
		check(Pick.pick(1) == 10);
		check(Pick.pick(0) == 0);
		check(Pick.pick(5) == 1);
	}

	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}
}
