class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Gate.both(true, true));
		check(!Gate.both(true, false));
		check(Gate.either(true, true));
		check(!Gate.either(false, false));
		check(Gate.assigns(true, true));
		check(!Gate.assigns(false, true));
	}
}
