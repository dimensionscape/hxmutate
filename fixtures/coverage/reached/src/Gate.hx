class Gate {
	public static function both(a:Int, b:Int):Bool {
		if (a > 0 && b > 0)
			return true;
		return false;
	}

	public static function never(a:Int):Bool {
		return a == 0;
	}
}
