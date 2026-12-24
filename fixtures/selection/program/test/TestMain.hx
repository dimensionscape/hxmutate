class TestMain {
	static function main() {
		if (!sys.FileSystem.exists("needed.txt"))
			Sys.exit(4);
		if (!Start.ready(1))
			Sys.exit(3);
		// As a `--cmd` line that packs or minifies the program would.
		if (Sys.getEnv("REWRITES_PROGRAM") == "yes") {
			var o = sys.io.File.append("bin/test.n");
			o.writeByte(0);
			o.close();
		}
		utest.UTest.run([new GateTest()]);
	}
}
