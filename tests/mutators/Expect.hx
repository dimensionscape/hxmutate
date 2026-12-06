package mutators;

import sys.io.File;

using StringTools;

/**
	What a mutator's fixture says should happen. `fixtures/mutators/NAME/expected.txt` has one line
	per mutant, in the order of the report:

	    FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT STATUS

	which is a `--list` line without its id and with the status the run gives it. The check runs
	`--list` (one type-check, no test run) and compares the lines with the status left off.
**/
class Expect {
	public static function expected(fixture:String):Array<String> {
		return File.getContent('fixtures/mutators/$fixture/expected.txt').replace("\r\n", "\n").trim().split("\n");
	}

	/** The expected lines without their status (the last word). **/
	public static function withoutStatus(lines:Array<String>):Array<String> {
		return [for (l in lines) l.substr(0, l.lastIndexOf(" "))];
	}

	/**
		The lines `--list` printed, without the id (the first word), without the ` CompileError` that
		ends a mutant which doesn't type-check, and without the count line at the end.
	**/
	public static function listed(lines:Array<String>):Array<String> {
		var result = [];
		for (i in 0...lines.length - 1) {
			var l = lines[i];
			var text = l.substr(l.indexOf(" ") + 1);
			if (text.endsWith(" CompileError"))
				text = text.substr(0, text.length - " CompileError".length);
			result.push(text);
		}
		return result;
	}
}
