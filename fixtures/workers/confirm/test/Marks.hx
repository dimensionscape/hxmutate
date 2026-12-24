import sys.FileSystem;
import sys.io.File;

/**
	How the tests go wrong, from `out/mode`: words, each with the runs it is about, such as `fail:1,3;other:4`. The Kth
	run of mutant ID leaves `out/load-ID-K`. Real load can't be made to fail a test reliably, so a run's number decides.
	A mark holds its program's own stamp, so the marks of one run can be told from another's in any order of the tests.
**/
class Marks {
	static var stamp = Sys.time() + " " + Std.random(1000000000);

	static function active():Null<String> {
		var id = Sys.getEnv("HXMUTATE_ACTIVE");
		return id == null || id == "" || id == "none" ? null : id;
	}

	/** Whether this is one of the copies of the unmutated tests that run at once: the baseline is on worker 1. **/
	public static function inTheRound():Bool {
		var worker = Sys.getEnv("HXMUTATE_WORKER");
		return active() == null && worker != null && worker != "" && worker != "1";
	}

	static function runsOf(word:String):Null<Array<String>> {
		for (entry in File.getContent("out/mode").split(";")) {
			var parts = entry.split(":");
			if (parts[0] == word)
				return parts.length > 1 ? parts[1].split(",") : [];
		}
		return null;
	}

	/** Whether `word` is one of the words. **/
	public static function has(word:String):Bool {
		return runsOf(word) != null;
	}

	/** Whether `word` is one of the words and `run` is one of its runs. **/
	public static function on(word:String, run:Int):Bool {
		var runs = runsOf(word);
		return runs != null && runs.indexOf("" + run) >= 0;
	}

	/** Leaves the mark of one more run of `name` with a mutant, and returns its number; 0 with no mutant. **/
	public static function mark(name:String):Int {
		var id = active();
		return id == null ? 0 : next('$name-$id');
	}

	/** Leaves the mark of one more copy of `name` with no mutant, and returns its number on this worker; 0 with a mutant, and on worker 1. **/
	public static function copy(name:String):Int {
		return inTheRound() ? next('copy-$name-' + Sys.getEnv("HXMUTATE_WORKER")) : 0;
	}

	static function next(name:String):Int {
		var k = 1;
		while (FileSystem.exists('out/$name-$k'))
			k++;
		File.saveContent('out/$name-$k', stamp);
		return k;
	}
}
