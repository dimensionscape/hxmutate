package hxcpp;

import hxmutate.Manifest;
import hxmutate.MutatorSettings;
import sys.io.File;

/**
	A build tool that hangs as hxcpp's does after a C++ error: `FakeBuild SETTINGS PIDFILE` writes a
	manifest of two mutants of `src/X.hx`, and with none left out prints a C++ error and never exits;
	with some left out it exits 0. It writes its pid on a line of PIDFILE.
**/
class FakeBuild {
	static function main() {
		var args = Sys.args();
		var s = MutatorSettings.read(args[0]);
		var pid:Dynamic = neko.Lib.load("std", "sys_get_pid", 0);
		var f = File.append(args[1]);
		f.writeString(Std.int(pid()) + "\n");
		f.close();
		var entries:Array<Dynamic> = [];
		for (i in 0...2) {
			var key = 'src/X.hx|$i|${i + 1}|ArithmeticOperator|0';
			entries.push({
				id: "00000000000" + i,
				index: i,
				key: key,
				file: "src/X.hx",
				mutatorName: "ArithmeticOperator",
				replacement: "-",
				location: {start: {line: 3, column: 1}, end: {line: 3, column: 2}},
				excluded: s.exclude.indexOf(key) >= 0
			});
		}
		Manifest.write(s.manifest, cast entries);
		if (s.exclude.length > 0)
			Sys.exit(0);
		Sys.println("Compiling group: haxe");
		Sys.println("./src/X.cpp:3:1: error: 'hxm_not_written' was not declared in this scope");
		Sys.println("Error: Build failed");
		Sys.stdout().flush();
		while (true)
			Sys.sleep(0.05);
	}
}
