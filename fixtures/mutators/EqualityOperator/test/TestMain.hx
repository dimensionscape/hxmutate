class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Cmp.atLeast(5, 5));
		check(Cmp.atLeast(6, 5));
		check(!Cmp.atLeast(4, 5));
		check(Cmp.same(1, 1));
		check(!Cmp.same(1, 2));
		check(Cmp.less(1, 5));
	}
}
