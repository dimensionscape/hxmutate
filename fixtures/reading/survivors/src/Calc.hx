class Calc {
	public static function sign(x:Int):Int {
		if (x > 0)
			return 1;
		if (x < 0)
			return -1;
		return 0;
	}

	public static function flag():Bool {
		return true;
	}
}
