class TestMain {
	static function main() {
		var h = new Holder();
		check(h.ints.limit(20) == 10 && h.ints.limit(3) == 3);
		check(h.strings.limit(11) == 10);
		check(h.ints.describe() == "some" && h.strings.describe() == "some");
		Sys.println("big " + h.ints.isBig(10) + " " + h.strings.isBig(10));
		var one = new Item("one");
		check(one.toString().substr(0, 3) == "one" && one.same(new Item("one")) && !one.same(new Item("two")));
	}

	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}
}
