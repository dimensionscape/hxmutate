class Calc {
	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	public static function scaled(a:Int):Int {
		return Util.twice(a) + 1;
	}
}
