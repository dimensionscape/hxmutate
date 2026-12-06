package hxmutate.runner;

import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;

/** `ignore` in `hxmutate.json` (`reading.md`, "Mutants no test can kill"): mutants that are not run, each with its reason. **/
class Ignore {
	/** Mutant id => reason, for the entries of `ignore`. **/
	public static function reasons(cfg:Settings):Map<String, String> {
		var map = new Map<String, String>();
		for (e in cfg.ignore)
			map.set(e.id, e.reason);
		return map;
	}

	/** How many entries of `ignore` name no mutant of `built`: the code has changed since they were written. **/
	public static function unnamed(cfg:Settings, built:Built):Int {
		var n = 0;
		for (e in cfg.ignore)
			if (!Lambda.exists(built.mutants, m -> m.id == e.id))
				n++;
		return n;
	}

	/** `hxmutate: 1 entry in ignore names no mutant` **/
	public static function unnamedLine(n:Int):String {
		return 'hxmutate: $n ' + (n == 1 ? "entry in ignore names no mutant" : "entries in ignore name no mutant");
	}
}
