package hxmutate.runner;

/** One part of a run in parts: part `k` of `n`, `k` from 1 to `n`. **/
typedef Part = {k:Int, n:Int}

/**
	`--shard K/N` (`incremental.md`, "Runs in parts"): the Kth of N parts of the mutants. A part is the
	mutants whose id, read as a number (12 hex digits), leaves the remainder K - 1 when divided by N, so the
	parts of one source don't overlap and together are every mutant, whatever the machine.
**/
class Shard {
	/** `K/N` as a part, or null when it isn't one: two plain numbers, `N` 1 or more, `K` from 1 to `N`. **/
	public static function parse(text:Null<String>):Null<Part> {
		if (text == null)
			return null;
		var at = text.indexOf("/");
		if (at < 1 || text.indexOf("/", at + 1) >= 0)
			return null;
		var k = Std.parseInt(text.substr(0, at)), n = Std.parseInt(text.substr(at + 1));
		if (k == null || n == null || "" + k != text.substr(0, at) || "" + n != text.substr(at + 1))
			return null;
		return k >= 1 && n >= 1 && k <= n ? {k: k, n: n} : null;
	}

	/** The remainder of the id, read as a hex number, divided by `n`. Floats hold the 48 bits of an id exactly. **/
	public static function remainder(id:String, n:Int):Int {
		var r = 0.0;
		for (i in 0...id.length) {
			var c = id.charCodeAt(i);
			var d = c >= "0".code && c <= "9".code ? c - "0".code : c >= "a".code && c <= "f".code ? c - "a".code + 10 : c >= "A".code && c <= "F".code ? c - "A".code + 10 : -1;
			if (d < 0)
				throw new Failure('the mutant id $id is not a number: --shard reads an id as hex digits');
			r = (r * 16 + d) % n;
		}
		return Std.int(r);
	}

	public static function takes(id:String, part:Part):Bool {
		return remainder(id, part.n) == part.k - 1;
	}

	/** The ids of `mutants` that `part` takes. **/
	public static function ids(mutants:Array<{id:String}>, part:Part):Map<String, Bool> {
		return [for (m in mutants) if (takes(m.id, part)) m.id => true];
	}

	/** The name of a part's report: `mutation-2of8.json`. **/
	public static function survivorsName(part:Part):String {
		return 'survivors-${part.k}of${part.n}.txt';
	}

	public static function fileName(part:Part):String {
		return 'mutation-${part.k}of${part.n}.json';
	}
}
