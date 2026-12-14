package hxmutate;

using StringTools;

/** Glob patterns over forward-slash paths: `**` any folders, `*` within one name, `?` one character. **/
class Glob {
	public static function toEReg(glob:String):EReg {
		var g = glob.replace("\\", "/");
		var re = new StringBuf();
		var i = 0;
		while (i < g.length) {
			var c = g.charAt(i);
			if (c == "*") {
				if (g.charAt(i + 1) == "*") {
					if (g.charAt(i + 2) == "/") {
						re.add("(?:.*/)?");
						i += 3;
					} else {
						re.add(".*");
						i += 2;
					}
					continue;
				}
				re.add("[^/]*");
			} else if (c == "?") {
				re.add("[^/]");
			} else if ("\\^$.|+()[]{}".indexOf(c) >= 0) {
				re.add("\\" + c);
			} else {
				re.add(c);
			}
			i++;
		}
		return new EReg("^" + re.toString() + "$", "");
	}

	public static function matches(glob:String, path:String):Bool {
		return toEReg(glob).match(Paths.normalize(path));
	}

	/** Whether the pattern, as `mutate` has it, starts with `!`: it leaves out the files it matches. **/
	public static inline function isExclusion(pattern:String):Bool {
		return pattern.charAt(0) == "!";
	}

	/** The pattern without its `!`. **/
	public static function bare(pattern:String):String {
		return isExclusion(pattern) ? pattern.substr(1) : pattern;
	}

	/**
		Whether the path is selected by the patterns: one without `!` matches it and none with `!` does,
		whatever the order of the patterns.
	**/
	public static function selected(patterns:Array<String>, path:String):Bool {
		var yes = false;
		for (p in patterns) {
			if (!matches(bare(p), path))
				continue;
			if (isExclusion(p))
				return false;
			yes = true;
		}
		return yes;
	}
}
