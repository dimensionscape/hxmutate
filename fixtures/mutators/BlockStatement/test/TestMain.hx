class TestMain {
	static function check(ok:Bool, ?pos:haxe.PosInfos) {
		if (!ok) {
			Sys.println('failed: line ${pos.lineNumber}');
			Sys.exit(1);
		}
	}

	static function logged(f:Void->Void):String {
		Blocks.log = [];
		f();
		return Blocks.log.join(",");
	}

	static function main() {
		check(new Blocks().made);
		check(logged(() -> Blocks.note("a")) == "a");
		check(logged(() -> Blocks.choose(true)) == "yes");
		check(logged(() -> Blocks.choose(false)) == "no");
		check(logged(() -> Blocks.each(["x", "y"])) == "x,y");
		check(logged(() -> Blocks.drain(["x", "y"])) == "y,x");
		check(logged(() -> Blocks.safe(["x"])) == "X");
		check(Blocks.size(true) == 64);
		check(logged(() -> Blocks.later("w")) == "w,w");
		check(logged(() -> Blocks.stop(false)) == "go");
	}
}
