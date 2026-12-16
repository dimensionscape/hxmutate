package hxmutate.runner;

using StringTools;

/** What `survivors.txt` shows after a line: the `#if` conditions a file, a function or a mutant is compiled under, each level only what the level above doesn't have. **/
typedef OnlyWhen = {
	?file:String,
	?fn:String,
	?mutant:String
}

/**
	The conditions of `reading.md`, "The survivors list". The compiler has already dropped the branches that weren't
	compiled, so they are read from the source text: the `#if`, `#elseif`, `#else` and `#end` lines. A branch's
	condition is its own for `#if`, and the earlier ones negated, joined with `&&`, for `#elseif` and `#else`.
**/
class Conditions {
	/** For each line (index 0 is line 1): the conditions it is under, outermost first. **/
	final stacks:Array<Array<String>> = [];
	/** What every line of code is under: the file is compiled only under these. **/
	final whole:Array<String> = [];

	public function new(source:String) {
		var lines = source.replace("\r", "").split("\n");
		var labels:Array<String> = [];
		var earlier:Array<Array<String>> = [];
		var codeStacks:Array<Array<String>> = [];
		for (line in lines) {
			var t = line.trim();
			if (t.startsWith("#if ") || t.startsWith("#if(")) {
				var c = condition(t.substr(3));
				earlier.push([]);
				labels.push(c);
				earlier[earlier.length - 1].push(c);
				stacks.push(labels.copy());
			} else if (t.startsWith("#elseif ") || t.startsWith("#elseif(")) {
				var c = condition(t.substr(7));
				var before = earlier[earlier.length - 1];
				if (before != null) {
					labels[labels.length - 1] = [for (b in before) negate(b)].concat([group(c)]).join(" && ");
					before.push(c);
				}
				stacks.push(labels.copy());
			} else if (t == "#else" || t.startsWith("#else ") || t.startsWith("#else//")) {
				var before = earlier.length == 0 ? null : earlier[earlier.length - 1];
				if (before != null)
					labels[labels.length - 1] = [for (b in before) negate(b)].join(" && ");
				stacks.push(labels.copy());
			} else if (t == "#end" || t.startsWith("#end ") || t.startsWith("#end//")) {
				labels.pop();
				earlier.pop();
				stacks.push(labels.copy());
			} else {
				stacks.push(labels.copy());
				if (t != "" && !t.startsWith("//") && !t.startsWith("/*") && !t.startsWith("*") && !t.startsWith("package") && !t.startsWith("#"))
					codeStacks.push(labels.copy());
			}
		}
		if (codeStacks.length > 0) {
			var first = codeStacks[0];
			for (i in 0...first.length) {
				if (!Lambda.foreach(codeStacks, s -> s.length > i && s[i] == first[i]))
					break;
				whole.push(first[i]);
			}
		}
	}

	/**
		The conditions of a mutant on line `line`, in a function that starts on line `fnLine` (null when the manifest has none);
		null when nothing is conditional.
	**/
	public function levels(fnLine:Null<Int>, line:Int):Null<OnlyWhen> {
		var mine = at(line);
		var fn = fnLine == null ? whole : at(fnLine);
		var common = 0;
		while (common < whole.length && common < fn.length && whole[common] == fn[common])
			common++;
		var fnOwn = fn.slice(common);
		var seen = whole.concat(fnOwn);
		var k = 0;
		while (k < seen.length && k < mine.length && seen[k] == mine[k])
			k++;
		var out:OnlyWhen = {};
		var any = false;
		var f = show(whole), g = show(fnOwn), m = show(mine.slice(k));
		if (f != null) {
			out.file = f;
			any = true;
		}
		if (g != null) {
			out.fn = g;
			any = true;
		}
		if (m != null) {
			out.mutant = m;
			any = true;
		}
		return any ? out : null;
	}

	function at(line:Int):Array<String>
		return line >= 1 && line <= stacks.length ? stacks[line - 1] : [];

	static function show(labels:Array<String>):Null<String> {
		if (labels.length == 0)
			return null;
		var parts = [for (l in labels) labels.length > 1 ? group(l) : l];
		return parts.join(" && ");
	}

	static function condition(text:String):String {
		var c = text.trim();
		var cut = c.indexOf("//");
		if (cut >= 0)
			c = c.substr(0, cut).trim();
		// `#if (a || b)` is `a || b`.
		while (c.startsWith("(") && c.endsWith(")") && balanced(c.substr(1, c.length - 2)))
			c = c.substr(1, c.length - 2).trim();
		return c;
	}

	static function balanced(s:String):Bool {
		var depth = 0;
		for (i in 0...s.length) {
			var ch = s.charAt(i);
			if (ch == "(")
				depth++;
			else if (ch == ")" && --depth < 0)
				return false;
		}
		return depth == 0;
	}

	/** `flash` is `!flash` and back; anything longer is in parentheses. **/
	static function negate(c:String):String {
		var simple = ~/^[A-Za-z0-9_.]+$/;
		if (simple.match(c))
			return "!" + c;
		if (c.startsWith("!") && simple.match(c.substr(1)))
			return c.substr(1);
		return "!(" + c + ")";
	}

	/** In parentheses when joined with others and made with `||`. **/
	static function group(c:String):String
		return c.indexOf("||") >= 0 && !(c.startsWith("(") && c.endsWith(")")) ? "(" + c + ")" : c;
}
