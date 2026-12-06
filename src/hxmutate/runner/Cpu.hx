package hxmutate.runner;

import sys.io.Process;

using StringTools;

/** The machine's logical processors, for the default number of workers. **/
class Cpu {
	/** `concurrency`'s default: half the logical processors, and at least 1 (`workers.md`, "Workers"). **/
	public static function defaultWorkers():Int {
		return Std.int(Math.max(1, Math.floor(logical() / 2)));
	}

	/** The logical processors, or 1 when they can't be found. **/
	public static function logical():Int {
		var n:Null<Int> = null;
		if (Sys.systemName() == "Windows")
			n = Std.parseInt(Sys.getEnv("NUMBER_OF_PROCESSORS"));
		if (n == null)
			n = Std.parseInt(output("nproc", []));
		if (n == null)
			n = Std.parseInt(output("sysctl", ["-n", "hw.logicalcpu"]));
		return n == null || n < 1 ? 1 : n;
	}

	static function output(program:String, args:Array<String>):String {
		try {
			var p = new Process(program, args);
			var out = p.stdout.readAll().toString();
			p.stderr.readAll();
			p.exitCode();
			p.close();
			return out.trim();
		} catch (_:Dynamic) {
			return "";
		}
	}
}
