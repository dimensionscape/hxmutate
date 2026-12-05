package hxmutate.runner;

using StringTools;

/** A line in a file, as the compiler names it. **/
typedef Place = {
	file:String,
	line:Int
}

/** One error in the compiler's output. **/
typedef CompilerError = {
	/** The mutant's key, when the error is in a mutant's replacement (see `Guard.MUTANT_FILE`); else null. **/
	key:Null<String>,
	/** Where the compiler reported it; null for an error in a mutant, which has no line of its own. **/
	at:Null<Place>,
	/** The places its further lines name (`Called from here`): in the order the compiler printed them. **/
	trace:Array<Place>,
	/** The first line of the message. **/
	message:String
}

/**
	Reads the compiler's errors. The format of an error depends on the hxml (`-D message.reporting`):
	`classic` (one line per error), `indent` (the same, with its further lines indented) and `pretty`
	(a block per error, with a code excerpt) all give the same errors here. See `docs/formats.md`.
**/
class CompilerErrors {
	static var colors = ~/\x1b\[[0-9;]*m/g;
	/** `FILE:LINE: characters 3-9 : MESSAGE`, also `character 3` and `lines 3-9`. **/
	static var classic = ~/^(.+?):(\d+): (?:characters? \d+(?:-\d+)?|lines \d+(?:-\d+)?) : (.*)$/;
	/** A pretty error's first line: `[ERROR] PLACE` or ` ERROR  PLACE` (colours removed). **/
	static var header = ~/^\[?(ERROR|WARNING)\]?\s+(\S.*)$/;
	static var place = ~/^(.+?):(\d+):/;
	static var traceLine = ~/^->\s+(.+?):(\d+):/;
	static var mutantName = ~/^hxmutate-mutant\[([^\]]+)\]/;
	/** The messages of lines that carry more about the error before them, not an error of their own. **/
	static var further = ~/^(\.\.\. |Called from here|Defined in this class|Defined here|Defined at|Referenced here|Build failure)/;

	/** The output without the colour codes of `-D message.reporting=pretty`. **/
	public static function plain(output:String):String {
		return colors.replace(output, "");
	}

	/** Every error in the output, in the order the compiler gave them; warnings are not errors. **/
	public static function parse(output:String):Array<CompilerError> {
		var errors:Array<CompilerError> = [];
		var cur:Null<CompilerError> = null;
		var pretty = false;
		for (raw in plain(output).split("\n")) {
			var line = raw.rtrim();
			var t = line.trim();
			if (t == "")
				continue;
			if (header.match(t)) {
				pretty = true;
				cur = header.matched(1) == "ERROR" ? open(header.matched(2), null) : null;
				if (cur != null)
					errors.push(cur);
				continue;
			}
			if (pretty) {
				if (cur == null)
					continue;
				if (traceLine.match(t))
					cur.trace.push({file: traceLine.matched(1), line: Std.parseInt(traceLine.matched(2))});
				else if (t.charAt(0) == "|" && cur.message == null) {
					var text = t.substr(1).trim();
					if (!~/^\^+$/.match(text))
						cur.message = text;
				}
				continue;
			}
			if (!classic.match(t))
				continue;
			var message = classic.matched(3).trim();
			var indented = line.charAt(0) == " " || line.charAt(0) == "\t";
			if (indented || further.match(message)) {
				if (cur != null)
					cur.trace.push({file: classic.matched(1), line: Std.parseInt(classic.matched(2))});
			} else if (message.startsWith("Warning :")) {
				cur = null;
			} else {
				cur = open(t, message);
				errors.push(cur);
			}
		}
		for (e in errors)
			if (e.message == null)
				e.message = "";
		return errors;
	}

	static function open(where:String, message:Null<String>):CompilerError {
		if (mutantName.match(where))
			return {key: mutantName.matched(1), at: null, trace: [], message: message};
		var at:Null<Place> = place.match(where) ? {file: place.matched(1), line: Std.parseInt(place.matched(2))} : null;
		return {key: null, at: at, trace: [], message: message};
	}

	/** Mutant key => the first error message in it. **/
	public static function inMutants(output:String):Map<String, String> {
		var found = new Map<String, String>();
		for (e in parse(output))
			if (e.key != null && !found.exists(e.key))
				found.set(e.key, e.message);
		return found;
	}
}
