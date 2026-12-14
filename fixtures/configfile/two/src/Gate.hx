class Gate {
	public static function open(level:Int, locked:Bool):Bool {
		return level > 2 && !locked;
	}

	public static function sameSide(a:Int, b:Int):Bool {
		return a == b;
	}
}
