package hxmutate.rt;

/**
	Which tests a list of patterns picks. A test is named `pack.Class.method`; a pattern is that
	name with `*` for any characters (`math.Vector2Test.*` is a whole class). Patterns are read in
	order: a match picks the test, a match of a pattern that starts with `!` takes it out again.
	A list of only `!` patterns starts from every test. An empty list picks none.
	Compiled into the user's tests: strings and arrays only.

	A list is read once, for any number of names (`new TestPick(patterns)`): a run's list may have hundreds of names, and
	a project thousands of tests, so a name with no `*` is compared whole.
**/
class TestPick {
	/** Each pattern without its `!`; for one whose only `*` is its last character, the text before it. **/
	var texts:Array<String> = [];
	/** 0: the text is the name; 1: the name starts with the text; 2: `matches`. **/
	var kinds:Array<Int> = [];
	var picks:Array<Bool> = [];
	/** What a name that no pattern matches is: picked when every pattern starts with `!`. **/
	var others:Bool;

	public function new(patterns:Array<String>) {
		others = patterns.length > 0;
		for (p in patterns) {
			var out = p.charAt(0) == "!";
			if (!out)
				others = false;
			var text = out ? p.substr(1) : p;
			var star = text.indexOf("*");
			var last = star >= 0 && star == text.length - 1;
			texts.push(last ? text.substr(0, star) : text);
			kinds.push(star < 0 ? 0 : last ? 1 : 2);
			picks.push(!out);
		}
	}

	/** Whether the test `name` is picked: the last pattern that matches it says. **/
	public function has(name:String):Bool {
		var i = texts.length;
		while (i-- > 0) {
			var text = texts[i];
			var kind = kinds[i];
			if (kind == 0 ? text == name : kind == 1 ? name.substr(0, text.length) == text : matches(text, name))
				return picks[i];
		}
		return others;
	}

	public static function selects(patterns:Array<String>, name:String):Bool
		return new TestPick(patterns).has(name);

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
