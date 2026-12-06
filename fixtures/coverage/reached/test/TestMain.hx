class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		// `a` is 0: `&&` never gets to `b > 0`.
		check(!Gate.both(0, 5));
	}
}
