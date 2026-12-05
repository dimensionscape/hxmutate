package mutators;

import sys.io.File;

using StringTools;

/**
	What a mutator's fixture says should happen. `fixtures/mutators/NAME/expected.txt` has one line
	per mutant, in the order of the report:

	    FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT STATUS

	which is a `--list` line without its id and with the status the run gives it. Item A3 adds
	`--list`, and its check can then compare these lines (id and status left off) without a test run.
**/
class Expect {
	/** The lines of a report, for mutants whose original code is on one line. **/
	public static function lines(report:Dynamic):Array<String> {
		var result = [];
		for (file in Reflect.fields(report.files)) {
			var f:Dynamic = Reflect.field(report.files, file);
			var source:Array<String> = (f.source : String).split("\n");
			for (m in (f.mutants : Array<Dynamic>)) {
				var l:{start:{line:Int, column:Int}, end:{line:Int, column:Int}} = m.location;
				if (l.start.line != l.end.line)
					throw '${file}:${l.start.line}: a mutant over several lines: expected.txt has one line per mutant';
				var original = source[l.start.line - 1].substring(l.start.column - 1, l.end.column - 1);
				result.push('$file:${l.start.line}:${l.start.column} ${m.mutatorName} $original -> ${m.replacement} ${m.status}');
			}
		}
		return result;
	}

	public static function expected(fixture:String):Array<String> {
		return File.getContent('fixtures/mutators/$fixture/expected.txt').replace("\r\n", "\n").trim().split("\n");
	}
}
