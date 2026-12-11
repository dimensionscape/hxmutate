// The other mutators are off here: this file gives BlockStatement mutants only.
@:noMutate("EqualityOperator", "LogicalOperator", "ConditionalExpression", "BooleanLiteral")
class Blocks {
	public static var log:Array<String> = [];

	public var made:Bool;

	public function new() {
		made = true;
		note("new");
	}

	public static function note(word:String):Void {
		log.push(word);
	}

	public static function noted(word:String) {
		log.push(word);
	}

	public static function first(items:Array<String>):String {
		return items[0];
	}

	public static function nothing():Void {}

	public static function choose(flag:Bool):Void {
		if (flag) {
			note("yes");
		} else {
			note("no");
		}
		if (flag) {}
	}

	public static function each(items:Array<String>):Void {
		for (item in items) {
			note(item);
		}
	}

	public static function drain(items:Array<String>):Void {
		while (items.length > 0) {
			note(items.pop());
		}
	}

	public static function once(items:Array<String>):Void {
		do {
			note(items.pop());
		} while (items.length > 0);
	}

	public static function safe(items:Array<String>):Void {
		try {
			note(items[0].toUpperCase());
		} catch (e:Dynamic) {
			note("none");
		}
	}

	public static function size(big:Bool):Int {
		var size:Int;
		if (big) {
			size = 64;
		} else {
			size = 16;
		}
		return size;
	}

	public static function later(word:String):Void {
		var add = function(w:String):Void {
			note(w);
		};
		var arrow = (w:String) -> note(w);
		add(word);
		arrow(word);
	}

	public static function stop(flag:Bool):Void {
		if (flag)
			return;
		note("go");
	}

	public static function nested(a:Bool, b:Bool):Void {
		if (a) {
			if (b) {
				note("ab");
			}
		}
	}

	// Left alone: each block ends in a `return` with a value, or a `throw`, and is how the function ends.
	public static function signOf(c:Bool):Int {
		if (c) {
			return 1;
		} else {
			return -1;
		}
	}

	public static function tried(c:Bool):Int {
		try {
			if (c)
				throw "no";
			return 1;
		} catch (e:Dynamic) {
			return 2;
		}
	}

	public static function fail(c:Bool):Int {
		if (c) {
			throw "no";
		} else {
			return 2;
		}
	}

	// Not how the function ends: the block before `return 0` can be emptied.
	public static function early(c:Bool):Int {
		if (c) {
			note("early");
			return 1;
		}
		return 0;
	}

	// In an inline function a block that returns is left alone: Haxe can't inline a return that isn't the last step.
	public static inline function sign(n:Int):Int {
		if (n < 0) {
			return -1;
		}
		return 1;
	}
}
