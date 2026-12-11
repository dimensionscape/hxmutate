class Totals {
	public static function add(total:Int, price:Int):Int {
		total += price;
		return total;
	}

	public static function take(total:Int, price:Int):Int {
		total -= price;
		return total;
	}

	public static function scale(total:Int, factor:Int):Int {
		total *= factor;
		return total;
	}

	public static function share(total:Float, factor:Float):Float {
		total /= factor;
		return total;
	}

	public static function rest(total:Int, factor:Int):Int {
		total %= factor;
		return total;
	}

	public static function shiftLeft(n:Int):Int {
		n <<= 1;
		return n;
	}

	public static function shiftRight(n:Int):Int {
		n >>= 1;
		return n;
	}

	public static function mask(n:Int):Int {
		n &= 3;
		return n;
	}

	public static function set(n:Int):Int {
		n |= 4;
		return n;
	}

	/** Left alone: a `+=` with a string literal on the right joins strings. **/
	public static function suffix(s:String):String {
		s += "!";
		return s;
	}

	/** Left alone: `*=` and `/=` with the literal `1` or `-1` on the right give the same value. **/
	public static function flip(x:Int):Int {
		x *= -1;
		return x;
	}

	public static function same(x:Float):Float {
		x /= 1;
		return x;
	}

	public static function unit(x:Float):Float {
		x *= (1.0);
		return x;
	}
}
