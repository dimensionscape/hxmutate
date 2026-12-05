class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Branch.pick(true) == 1);
		check(Branch.pick(false) == 0);
		check(Branch.word(true) == "yes");
		check(Branch.loop(true, false) == 1);
		check(Branch.forever(3) == 3);
		check(Branch.assigned(true) == 1);
		check(Branch.assigned(false) == 0);
	}
}
