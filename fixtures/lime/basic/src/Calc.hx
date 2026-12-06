/** A few small rules to mutate. **/
class Calc {
	public static function clamp(n:Int, low:Int, high:Int):Int {
		if (n < low)
			return low;
		if (n > high)
			return high;
		return n;
	}

	public static function isEven(n:Int):Bool {
		return n % 2 == 0;
	}

	public static function inRange(n:Int, low:Int, high:Int):Bool {
		return n >= low && n <= high;
	}
}
