class Calc {
	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	public static function both(a:Bool, b:Bool):Bool {
		return a && b;
	}

	public static function same(a:Int, b:Int):Bool {
		return a == b;
	}

	public static function pick(flag:Bool, x:Int):Int {
		if (flag)
			return x;
		return -x;
	}

	public static function weak(a:Int):Bool {
		return a != 0;
	}
}
