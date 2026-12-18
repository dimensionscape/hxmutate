package hxmutate.rt;

/**
	What the tests reach. With `HXMUTATE_COVERAGE=FILE` set, every `Active.is(n)` marks `n`. A
	test framework's adapter calls `testStart` and `testEnd` around each test; the marks made
	between them are appended to FILE as one line, flushed, so a crash loses one test at most.
	A mark made while no test runs is appended on its own the first time it is made.
	Lines (tab-separated, marks are build indices separated by spaces; `docs/formats.md`):

		test	NAME	SECONDS	MARKS
		outside	MARKS

	Tests may start threads, and every thread reaches guards: marking never grows an array that
	threads share (two threads growing one array at once make Neko throw `$ablit`). The build's table
	of mutants (`hxmutate_ids`) names every index that can be marked, so each gets a fixed slot in
	arrays made when recording starts, and a mark is a write of the same value to the same place,
	however many threads make it. An index with no slot (a test of the runtime, with no table) is
	marked the slow way, which is not for threads.

	Compiled into the user's tests and run before their statics exist: use `Sys`, files, arrays
	and strings, and nothing else (`Host` and `Appender`: Node's `process` and `fs` on JS). Statics
	here have no initial value for that reason.
**/
@:keep
class Coverage {
	/** True while marks are recorded: `Active.is` calls `mark` only then. **/
	public static var recording:Bool;

	static var started:Bool;
	/** Indices with no slot, marked in the running test and again marked outside any test: sets of indices, in `BUCKETS` buckets by `index % BUCKETS`. **/
	static var inTest:Array<Array<Int>>;
	static var outside:Array<Array<Int>>;
	/** The running test's marks of indices with no slot, in the order made; null when no test runs. **/
	static var marks:Null<Array<Int>>;
	static var name:String;
	static var began:Float;
	static var file:Null<Appender>;

	/** The slots: an index is at the slot of this open-addressing table that holds it, and -1 is a free slot. Made when recording starts, only read after. **/
	static var slots:Null<Array<Int>>;
	/** Per slot: the number of the test it was last marked in (1, 2, …), the order of that mark, and whether it was marked outside any test. **/
	static var seenIn:Array<Int>;
	static var order:Array<Int>;
	static var seenOut:Array<Bool>;
	/** Per block of `BLOCK` slots: the number of the last test that marked one in it, so that a test's end looks only at the blocks it marked in. **/
	static var blocks:Array<Int>;
	/** The number of the running test, and how many first marks there have been (two threads may take one number, which only ties their marks). **/
	static var testNo:Int;
	static var made:Int;

	/** A test begins. One that was still running is ended first. Does nothing when nothing is recorded. **/
	public static function testStart(name:String):Void {
		init();
		if (!recording)
			return;
		if (marks != null)
			testEnd();
		Coverage.name = clean(name);
		testNo++;
		marks = [];
		began = time();
	}

	/** The running test ends: its line is written. Does nothing when no test runs. **/
	public static function testEnd():Void {
		if (!recording || marks == null)
			return;
		var seconds = time() - began;
		var loose = marks;
		marks = null;
		var line = "test\t" + name + "\t" + seconds + "\t" + reached().concat(loose).join(" ") + "\n";
		for (i in loose)
			forget(inTest, i);
		write(line);
	}

	/** Called by `Active.is` while recording. **/
	public static function mark(index:Int):Void {
		if (!recording || index < 0)
			return;
		var p = slot(index);
		if (p >= 0) {
			if (marks != null) {
				var no = testNo;
				if (seenIn[p] != no) {
					blocks[p >> BLOCK_BITS] = no;
					order[p] = ++made;
					seenIn[p] = no;
				}
			} else if (!seenOut[p]) {
				seenOut[p] = true;
				write("outside\t" + index + "\n");
			}
			return;
		}
		var running = marks;
		if (running != null) {
			if (first(inTest, index))
				running.push(index);
		} else if (first(outside, index))
			write("outside\t" + index + "\n");
	}

	/** Reads `HXMUTATE_COVERAGE` once. `Active` calls it before its first answer; so does `testStart`. **/
	public static function init():Void {
		if (started)
			return;
		started = true;
		var path = Host.getEnv(Env.COVERAGE);
		if (path != null && path != "")
			open(path);
	}

	/**
		Records to `path` (appended to), from now on. Called by `init`; a test of the runtime calls it
		too. `ids` is the table of mutants (the text of `hxmutate_ids`) that the slots are made from: the
		build's own when left out.
	**/
	public static function open(path:String, ?ids:String):Void {
		if (!Host.available())
			return;
		close();
		file = new Appender(path);
		inTest = [];
		outside = [];
		marks = null;
		testNo = 0;
		made = 0;
		makeSlots(ids != null ? ids : haxe.Resource.getString(Env.IDS_RESOURCE));
		started = true;
		recording = true;
	}

	/** Stops recording and closes the file. **/
	public static function close():Void {
		recording = false;
		marks = null;
		if (file != null)
			file.close();
		file = null;
	}

	/** The indices of the running test that have a slot, in the order they were first marked. **/
	static function reached():Array<Int> {
		var table = slots;
		if (table == null)
			return [];
		var no = testNo;
		var found:Array<Int> = [];
		for (b in 0...blocks.length)
			if (blocks[b] == no)
				for (p in b * BLOCK...((b + 1) * BLOCK < table.length ? (b + 1) * BLOCK : table.length))
					if (seenIn[p] == no)
						found.push(p);
		found.sort((a, b) -> order[a] - order[b]);
		return [for (p in found) table[p]];
	}

	/** The slot that holds `index`, or -1 when it has none. **/
	static function slot(index:Int):Int {
		var table = slots;
		if (table == null)
			return -1;
		var size = table.length;
		var s = index % size;
		for (_ in 0...size) {
			var held = table[s];
			if (held == index)
				return s;
			if (held < 0)
				return -1;
			s = s + 1 == size ? 0 : s + 1;
		}
		return -1;
	}

	/** Makes a slot for each index of `ids` (`ID=INDEX,ID=INDEX`), and the arrays that go with them. **/
	static function makeSlots(ids:Null<String>):Void {
		slots = null;
		if (ids == null || ids == "")
			return;
		var found:Array<Int> = [];
		for (entry in ids.split(",")) {
			var at = entry.indexOf("=");
			var index = at > 0 ? Std.parseInt(entry.substr(at + 1)) : null;
			if (index != null && index >= 0)
				found.push(index);
		}
		if (found.length == 0)
			return;
		var size = found.length * 2 + 1;
		var table = [for (_ in 0...size) -1];
		for (index in found) {
			var s = index % size;
			while (table[s] >= 0 && table[s] != index)
				s = s + 1 == size ? 0 : s + 1;
			table[s] = index;
		}
		seenIn = [for (_ in 0...size) 0];
		order = [for (_ in 0...size) 0];
		seenOut = [for (_ in 0...size) false];
		blocks = [for (_ in 0...(size >> BLOCK_BITS) + 1) 0];
		slots = table;
	}

	/**
		Indices are numbers the mutator makes up from the mutants (up to 28 bits), not 0, 1, 2…: a set
		is an array of `BUCKETS` buckets, and a bucket holds the indices that end alike.
	**/
	static inline var BUCKETS = 512;

	/** How many slots a block holds: `1 << BLOCK_BITS`. **/
	static inline var BLOCK = 64;

	/**
		The block of slot `p` is `p >> BLOCK_BITS`. Not `Std.int(p / BLOCK)`: on Neko `Std.int` calls `Math`, which
		isn't ready when a mutant in a class's `__init__` is reached.
	**/
	static inline var BLOCK_BITS = 6;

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
		if (file != null)
			file.write(line);
	}

	static function time():Float {
		return Host.time();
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
