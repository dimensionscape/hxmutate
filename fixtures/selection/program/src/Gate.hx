class Gate {
	public static function isOpen(n:Int):Bool {
		return n > 2;
	}

	public static function isShut(n:Int):Bool {
		return n < 2;
	}

	public static function same(a:Int, b:Int):Bool {
		return a == b;
	}

	public static function other(a:Int, b:Int):Bool {
		return a != b;
	}
}
