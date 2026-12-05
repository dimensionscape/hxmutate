class Gate {
	public static function both(a:Bool, b:Bool):Bool {
		return a && b;
	}

	public static function either(a:Bool, b:Bool):Bool {
		return a || b;
	}

	public static function assigns(a:Bool, b:Bool):Bool {
		var x:Bool;
		return a && (x = b);
	}
}
