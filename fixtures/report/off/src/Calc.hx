class Calc {
	public static function isAdult(age:Int):Bool {
		return age > 18;
	}

	/** Exits with status 3 when `n` is not 0. **/
	public static function stopIfZero(n:Int):Void {
		if (n != 0)
			Sys.exit(3);
	}
}
