import sys.FileSystem;
import sys.io.File;

/**
	What each test does, from `out/script`: entries such as `fail:B:1;hang:C:*;needs:D:C;round:B`. Each program writes the
	names of its tests, as they start, to a file of its own: `out/mutant-ID-K` for the Kth run of mutant ID, `out/none-W-K` with no mutant on worker W.

	- `fail:T:RUNS`, `hang:T:RUNS`, `exit:T:RUNS`: with a mutant, in these runs of T (`1,3`, or `*` for all of them).
	- `needs:T:OTHER`: T fails when OTHER didn't run before it in the same program, with a mutant or without.
	- `round:T`: T fails when copies of all the unmutated tests run at once.
	- `again:T`: T fails on worker 2 when only some of the unmutated tests run, as when its class runs again under load.
**/
class Script {
	static var file:Null<String> = null;
	static var ran:Array<String> = [];

	static function env(name:String):String {
		var v = Sys.getEnv(name);
		return v == null ? "" : v;
	}

	/** Test `name` runs: whether it passes. **/
	public static function step(name:String):Bool {
		Size.both(false, false);
		Size.same(2, 2);
		var id = env("HXMUTATE_ACTIVE"), worker = env("HXMUTATE_WORKER");
		var mutant = id != "" && id != "none";
		var of = mutant ? 'mutant-$id-' : 'none-$worker-';
		if (file == null) {
			var k = 1;
			while (FileSystem.exists('out/$of$k'))
				k++;
			file = 'out/$of$k';
		}
		ran.push(name);
		File.saveContent(file, ran.join(" "));
		var n = 0;
		if (mutant)
			for (f in FileSystem.readDirectory("out"))
				if (f.substr(0, of.length) == of && File.getContent("out/" + f).split(" ").indexOf(name) >= 0)
					n++;
		var passes = true;
		for (entry in File.getContent("out/script").split(";")) {
			var p = entry.split(":");
			if (p[1] != name)
				continue;
			var now = mutant && p.length > 2 && (p[2] == "*" || p[2].split(",").indexOf("" + n) >= 0);
			switch p[0] {
				case "fail" if (now):
					passes = false;
				case "hang" if (now):
					Sys.sleep(60);
				case "exit" if (now):
					Sys.exit(3);
				case "needs" if (ran.indexOf(p[2]) < 0):
					passes = false;
				case "round" if (!mutant && worker != "" && worker != "1" && env("HXMUTATE_TESTS") == ""):
					passes = false;
				case "again" if (!mutant && worker == "2" && env("HXMUTATE_TESTS") != ""):
					passes = false;
				default:
			}
		}
		return passes;
	}
}
