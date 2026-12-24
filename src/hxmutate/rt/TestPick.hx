package hxmutate.rt;

/**
	Which tests a list of patterns picks. A test is named `pack.Class.method`; a pattern is that
	name with `*` for any characters (`math.Vector2Test.*` is a whole class). Patterns are read in
	order: a match picks the test, a match of a pattern that starts with `!` takes it out again.
	A list of only `!` patterns starts from every test. An empty list picks none.
	Compiled into the user's tests: strings and arrays only.
**/
class TestPick {
	public static function selects(patterns:Array<String>, name:String):Bool {
		var picked = patterns.length > 0;
		for (p in patterns)
			if (p.charAt(0) != "!") {
				picked = false;
				break;
			}
		for (p in patterns) {
			if (p.charAt(0) == "!") {
				if (picked && matches(p.substr(1), name))
					picked = false;
			} else if (!picked && matches(p, name))
				picked = true;
		}
		return picked;
	}

	/** `name` is `pattern`, where `*` stands for any characters (none included). **/
	public static function matches(pattern:String, name:String):Bool {
		var p = 0, n = 0;
		var star = -1, mark = 0;
		while (n < name.length) {
			if (p < pattern.length && pattern.charAt(p) == "*") {
				star = p++;
				mark = n;
			} else if (p < pattern.length && pattern.charAt(p) == name.charAt(n)) {
				p++;
				n++;
			} else if (star >= 0) {
				p = star + 1;
				n = ++mark;
			} else
				return false;
		}
		while (p < pattern.length && pattern.charAt(p) == "*")
			p++;
		return p == pattern.length;
	}
}
