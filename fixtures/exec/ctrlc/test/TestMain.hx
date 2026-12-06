class TestMain {
	static function main() {
		if (Sys.args()[0] == "child")
			while (true)
				Sys.sleep(0.05);
		var pid:Dynamic = neko.Lib.load("std", "sys_get_pid", 0);
		Server.start(Sys.programPath(), Std.int(pid()), "out/pids.txt");
	}
}