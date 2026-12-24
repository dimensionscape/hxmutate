package hxmutate.runner;

import haxe.Timer;
import sys.FileSystem;
import sys.io.File;
import sys.thread.Mutex;

using StringTools;

/** The most seconds each test may take in a mutant's run: its time in the baseline (`seconds`, by name) × `factor` + `plus`. **/
typedef TestLimits = {
	seconds:Map<String, Float>,
	factor:Float,
	plus:Float
}

/**
	The time limit for each test of one run (`time.md`, "A time limit for each test"). It follows the results file that
	the tests write while they run (`rt/UtestAdapter`: a line when a test starts and one when it ends), so the test
	program needs nothing more: `Exec.run` and `BrowserRun.run` ask a few times a second whether the test that runs now is `late`.
**/
class TestClock {
	final file:String;
	final limits:TestLimits;
	final now:Void->Float;

	/** The bytes of the file read so far: whole lines. **/
	var at = 0;

	/** The test that runs now, null between two tests, and when it was first seen to run: never before it started. **/
	var test:Null<String> = null;
	var since = 0.0;

	/** `file` is the run's own results file; `now` is the clock in seconds. **/
	public function new(file:String, limits:TestLimits, ?now:Void->Float) {
		this.file = file;
		this.limits = limits;
		this.now = now == null ? Timer.stamp : now;
	}

	/** `limits` for a machine that is `scale` times slower, and `times` as long in all: three times for a long try. **/
	public static function scaled(limits:TestLimits, scale:Float, times:Int):TestLimits {
		return {seconds: limits.seconds, factor: limits.factor * scale * times, plus: limits.plus * times};
	}

	/** A command of the run starts: a test the one before it ended in the middle of is not this one's. `files` as for `late`. **/
	public function begin(files:Mutex):Void {
		read(files);
		test = null;
	}

	/**
		Whether the test that runs now has run longer than its limit. One the baseline didn't have has none. `files` is held
		while the file is open: on Windows a process started then would keep it open.
	**/
	public function late(files:Mutex):Bool {
		read(files);
		if (test == null || !limits.seconds.exists(test))
			return false;
		return now() - since > limits.seconds.get(test) * limits.factor + limits.plus;
	}

	/** Reads the whole lines that were added since the last time. **/
	function read(files:Mutex):Void {
		var size = try FileSystem.exists(file) ? FileSystem.stat(file).size : 0 catch (_:Dynamic) 0;
		if (size <= at)
			return;
		var text = "";
		files.acquire();
		try {
			var f = File.read(file, true);
			try {
				f.seek(at, SeekBegin);
				var bytes = f.read(size - at);
				var end = bytes.length;
				while (end > 0 && bytes.get(end - 1) != "\n".code)
					end--;
				text = bytes.getString(0, end);
				at += end;
			} catch (_:Dynamic) {}
			f.close();
		} catch (_:Dynamic) {}
		files.release();
		for (line in text.split("\n")) {
			var f = line.rtrim().split("\t");
			if (f[0] == "start" && f.length > 1) {
				test = f[1];
				since = now();
			} else if (f[0] == "test" && f.length > 1 && f[1] == test)
				test = null;
		}
	}
}
