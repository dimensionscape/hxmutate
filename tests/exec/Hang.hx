package exec;

import sys.io.File;
import sys.io.Process;

/**
	A program that never ends, for the tests to stop: `Hang parent FILE` starts `Hang child FILE`,
	and each writes its pid on a line of FILE.
**/
class Hang {
	static function main() {
		var args = Sys.args();
		var pid:Dynamic = neko.Lib.load("std", "sys_get_pid", 0);
		var f = File.append(args[1]);
		f.writeString(args[0] + " " + Std.int(pid()) + "\n");
		f.close();
		if (args[0] == "parent")
			new Process("neko", [Sys.programPath(), "child", args[1]]);
		while (true)
			Sys.sleep(0.05);
	}
}