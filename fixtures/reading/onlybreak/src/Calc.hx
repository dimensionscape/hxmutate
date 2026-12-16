class Calc {
	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	/** Only build a runs a test of it. **/
	public static function isSenior(age:Int):Bool {
		return age >= 65;
	}

	public static function sameSide(a:Int, b:Int):Bool {
		return a == b;
	}

	/** No test of either build reaches it. **/
	public static function bothOn(a:Bool, b:Bool):Bool {
		return a && b;
	}

	// Only build b compiles this: it defines only_b.
	#if only_b
	public static function isNegative(n:Int):Bool {
		return n < 0;
	}
	#end
}
