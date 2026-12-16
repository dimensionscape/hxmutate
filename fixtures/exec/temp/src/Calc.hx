class Calc {
	public static function sign(n:Int):Int {
		if (n > 0)
			return 1;
		if (n < 0)
			return -1;
		return 0;
	}

	public static function inRange(n:Int, low:Int, high:Int):Bool {
		return n >= low && n <= high;
	}

	public static function isEdge(n:Int, low:Int, high:Int):Bool {
		return n == low || n == high;
	}

	public static function parity(n:Int):String {
		return n % 2 == 0 ? "even" : "odd";
	}

	public static function flag(on:Bool):Bool {
		var result = false;
		if (on)
			result = true;
		return result;
	}

	/** No test calls it. **/
	public static function unused(a:Int, b:Int):Bool {
		return a != b && !(a > b);
	}
}
