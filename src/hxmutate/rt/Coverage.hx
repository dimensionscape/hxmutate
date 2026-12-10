package hxmutate.rt;

/**
	What the tests reach. With `HXMUTATE_COVERAGE=FILE` set, every `Active.is(n)` marks `n`. A
	test framework's adapter calls `testStart` and `testEnd` around each test; the marks made
	between them are appended to FILE as one line, flushed, so a crash loses one test at most.
	A mark made while no test runs is appended on its own the first time it is made.
	Lines (tab-separated, marks are build indices separated by spaces; `docs/formats.md`):

		test	NAME	SECONDS	MARKS
		outside	MARKS

	Compiled into the user's tests and run before their statics exist: use `Sys`, files, arrays
	and strings, and nothing else. Statics here have no initial value for that reason.
**/
@:keep
class Coverage {
	/** True while marks are recorded: `Active.is` calls `mark` only then. **/
	public static var recording:Bool;

	static var started:Bool;
	/** Marked in the running test, and again marked outside any test: sets of indices, in `BUCKETS` buckets by `index % BUCKETS`. **/
	static var inTest:Array<Array<Int>>;
	static var outside:Array<Array<Int>>;
	/** The marks of the running test in the order made; null when no test runs. **/
	static var marks:Null<Array<Int>>;
	static var name:String;
	static var began:Float;
	#if sys
	static var file:sys.io.FileOutput;
	#end

	/** A test begins. One that was still running is ended first. Does nothing when nothing is recorded. **/
	public static function testStart(name:String):Void {
		init();
		if (!recording)
			return;
		if (marks != null)
			testEnd();
		Coverage.name = clean(name);
		marks = [];
		began = time();
	}

	/** The running test ends: its line is written. Does nothing when no test runs. **/
	public static function testEnd():Void {
		if (!recording || marks == null)
			return;
		var seconds = time() - began;
		var line = "test\t" + name + "\t" + seconds + "\t" + marks.join(" ") + "\n";
		for (i in marks)
			forget(inTest, i);
		marks = null;
		write(line);
	}

	/** Called by `Active.is` while recording. **/
	public static function mark(index:Int):Void {
		if (!recording || index < 0)
			return;
		if (marks != null) {
			if (!first(inTest, index))
				return;
			marks.push(index);
		} else if (first(outside, index))
			write("outside\t" + index + "\n");
	}

	/** Reads `HXMUTATE_COVERAGE` once. `Active` calls it before its first answer; so does `testStart`. **/
	public static function init():Void {
		if (started)
			return;
		started = true;
		#if sys
		var path = Sys.getEnv(Env.COVERAGE);
		if (path != null && path != "")
			open(path);
		#end
	}

	/** Records to `path` (appended to), from now on. Called by `init`; a test of the runtime calls it too. **/
	public static function open(path:String):Void {
		#if sys
		close();
		file = sys.io.File.append(path, true);
		inTest = [];
		outside = [];
		marks = null;
		started = true;
		recording = true;
		#end
	}

	/** Stops recording and closes the file. **/
	public static function close():Void {
		#if sys
		recording = false;
		marks = null;
		if (file != null)
			file.close();
		file = null;
		#end
	}

	/**
		Indices are numbers the mutator makes up from the mutants (up to 28 bits), not 0, 1, 2…: a set
		is an array of `BUCKETS` buckets, and a bucket holds the indices that end alike.
	**/
	static inline var BUCKETS = 512;

	/** True the first time `index` is seen in `seen`; sets it. **/
	static function first(seen:Array<Array<Int>>, index:Int):Bool {
		var b = index % BUCKETS;
		while (seen.length <= b)
			seen.push(null);
		var bucket = seen[b];
		if (bucket == null) {
			bucket = [];
			seen[b] = bucket;
		}
		if (bucket.indexOf(index) >= 0)
			return false;
		bucket.push(index);
		return true;
	}

	/** Takes `index` out of `seen`. **/
	static function forget(seen:Array<Array<Int>>, index:Int):Void {
		var b = index % BUCKETS;
		if (b < seen.length && seen[b] != null)
			seen[b].remove(index);
	}

	static function write(line:String):Void {
		#if sys
		if (file == null)
			return;
		file.writeString(line);
		file.flush();
		#end
	}

	static function time():Float {
		#if sys
		return Sys.time();
		#else
		return 0;
		#end
	}

	/** A name with no tab or line break in it, so that it stays one field. **/
	static function clean(text:String):String {
		var out = new StringBuf();
		for (i in 0...text.length) {
			var c = text.charCodeAt(i);
			out.addChar(c == 9 || c == 10 || c == 13 ? 32 : c);
		}
		return out.toString();
	}
}
