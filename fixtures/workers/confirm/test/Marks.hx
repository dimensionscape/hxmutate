import sys.FileSystem;
import sys.io.File;

/**
	How the tests go wrong, from `out/mode`: a word and the runs it is about, such as `fail:1,3`. The Kth run of
	mutant ID leaves `out/load-ID-K`. Real load can't be made to fail a test reliably, so a run's number decides.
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

	public static function word():String {
		return File.getContent("out/mode").split(":")[0];
	}

	/** Whether the word is `word` and `run` is one of its runs. **/
	public static function on(word:String, run:Int):Bool {
		var mode = File.getContent("out/mode").split(":");
		return mode[0] == word && mode[1].split(",").indexOf("" + run) >= 0;
	}

	/** Leaves the mark of one more run of `name` with a mutant, and returns its number; 0 with no mutant. **/
	public static function mark(name:String):Int {
		var id = active();
		if (id == null)
			return 0;
		var k = 1;
		while (FileSystem.exists('out/$name-$id-$k'))
			k++;
		File.saveContent('out/$name-$id-$k', stamp);
		return k;
	}
}
