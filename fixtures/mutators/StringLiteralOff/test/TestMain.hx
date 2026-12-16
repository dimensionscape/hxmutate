class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function main() {
		check(Words.status() == "ready");
		check(Words.blank() == "");
		check(Words.id(1) == "id-1");
		check(Words.joined(2) == "id-2");
		check(Words.code("a") == 1);
		check(Words.code("b") == 2);
		check(Words.code("c") == 0);
		check(Words.greet() == "world");
		check(Words.marked() == 1);
		check(Words.tag() == "tag");
		check(Words.lookup(["key" => 5]) == 5);
		check(Words.nativeCode() == "ab");
		check(Words.on());
	}
}