class Calc {
	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	/** The tests call it but check nothing: its mutants survive. **/
	public static function bothOn(a:Bool, b:Bool):Bool {
		return a && b;
	}
}
