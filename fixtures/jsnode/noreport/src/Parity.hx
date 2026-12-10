class Parity {
	public static function isEven(n:Int):Bool {
		return n % 2 == 0;
	}

	/** Its test checks one case only, so a change of `>` survives. **/
	public static function positive(n:Int):Bool {
		return n > 0;
	}
}
