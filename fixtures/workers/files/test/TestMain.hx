import sys.io.File;

/**
	Each run writes `start` and `end` to `out/runs/WORKER.txt`, with a pause between. If two runs
	shared a worker number at once, its file would hold two `start`s in a row.
**/
class TestMain extends utest.Test {
	function testSizes() {
		var w = Sys.getEnv("HXMUTATE_WORKER");
		var log = "out/runs/" + (w == null || w == "" ? "none" : w) + ".txt";
		append(log, "start");
		Sys.sleep(0.3);
		utest.Assert.isTrue(Size.big(20));
		utest.Assert.isTrue(Size.small(1));
		utest.Assert.isFalse(Size.both(true, false));
		append(log, "end");
	}

	static function append(path:String, word:String) {
		var f = File.append(path);
		f.writeString(word + "\n");
		f.close();
	}

	static function main() {
		utest.UTest.run([new TestMain()]);
	}
}
