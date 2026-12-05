class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Flags.yes());
		check(Flags.flip(false));
		check(!Flags.flip(true));
		check(Flags.twice(3) == 6);
	}
}
