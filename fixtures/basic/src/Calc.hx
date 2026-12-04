class Calc {
	static inline var ON = true;

	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	public static function both(a:Bool, b:Bool):Bool {
		return a && b;
	}

	public static function sign(x:Int):Int {
		if (x > 0)
			return 1;
		return 0;
	}

	public static function halve(x:Int):Int {
		while (x > 0)
			x = Std.int(x / 2);
		return x;
	}

	@:noMutate("ConditionalExpression")
	public static function ready(a:Bool, b:Bool):Int {
		if (a && b)
			return 1;
		return 0;
	}

	public static function notEmpty(s:String):Bool {
		return !(s.length == 0);
	}

	public static function flag():Bool {
		return true;
	}

	@:noMutate
	public static function ignored(a:Int, b:Int):Bool {
		return a == b;
	}

	public static function on():Bool {
		return ON;
	}

	public static function bit(b:Bool):Int {
		return switch (b) {
			case true: 1;
			case false: 0;
		}
	}

	public static function opt(x:Bool = true):Bool {
		return x;
	}
}

@:noMutate
class Skipped {
	public static function more(a:Int, b:Int):Bool {
		return a > b && a != 0;
	}
}
