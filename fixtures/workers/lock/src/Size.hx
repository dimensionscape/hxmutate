class Size {
	public static function small(n:Int):Bool {
		return n < 3;
	}

	public static function big(n:Int):Bool {
		return n > 10;
	}

	public static function both(a:Bool, b:Bool):Bool {
		return a && b;
	}
}
