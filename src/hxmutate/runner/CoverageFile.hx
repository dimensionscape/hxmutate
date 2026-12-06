package hxmutate.runner;

import sys.FileSystem;
import sys.io.File;

/** One test's line of the coverage file: its name, how long it took, and the build indices it marked (sorted, each once). **/
typedef TestCoverage = {
	name:String,
	seconds:Float,
	marks:Array<Int>
}

/** What the runtime recorded: the indices marked outside any test, and each test in the order it ended. **/
typedef CoverageData = {
	outside:Array<Int>,
	tests:Array<TestCoverage>
}

/**
	Reads the file `rt/Coverage.hx` wrote (`docs/formats.md`, "Saved results and coverage"). The
	marks are build indices; `Reach` turns them into mutants through the manifest.
**/
class CoverageFile {
	/** The file's contents, or null when there is no file (the runtime never started recording). **/
	public static function read(path:String):Null<CoverageData> {
		return FileSystem.exists(path) ? parse(File.getContent(path)) : null;
	}

	/**
		A line that doesn't end in a line break is half written (a crash) and is left out, and so is a
		line that isn't `outside` or `test` with its fields. A test that ends twice gives two entries.
	**/
	public static function parse(text:String):CoverageData {
		var outside = new Map<Int, Bool>();
		var tests:Array<TestCoverage> = [];
		var lines = text.split("\n");
		lines.pop();
		for (line in lines) {
			if (line.charAt(line.length - 1) == "\r")
				line = line.substr(0, line.length - 1);
			var f = line.split("\t");
			if (f[0] == "outside" && f.length == 2) {
				for (i in marks(f[1]))
					outside.set(i, true);
			} else if (f[0] == "test" && f.length == 4) {
				var seconds = Std.parseFloat(f[2]);
				tests.push({name: f[1], seconds: Math.isNaN(seconds) ? 0 : seconds, marks: sorted(marks(f[3]))});
			}
		}
		return {outside: sorted([for (i in outside.keys()) i]), tests: tests};
	}

	static function marks(text:String):Array<Int> {
		var out = [];
		for (p in text.split(" ")) {
			var i = Std.parseInt(p);
			if (i != null && i >= 0)
				out.push(i);
		}
		return out;
	}

	static function sorted(list:Array<Int>):Array<Int> {
		var seen = new Map<Int, Bool>();
		var out = [for (i in list) if (!seen.exists(i)) {
			seen.set(i, true);
			i;
		}];
		out.sort((a, b) -> a - b);
		return out;
	}
}
