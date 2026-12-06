class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Steps.up(3) == 4);
		check(Steps.down(3) == 2);
		check(Steps.upFirst(3) == 4);
		check(Steps.downFirst(3) == 2);
		check(Steps.taken(3) == 4);
	}
}
