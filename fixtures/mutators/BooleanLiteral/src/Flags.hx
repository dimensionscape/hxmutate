class Flags {
	public static function yes():Bool {
		return true;
	}

	public static function no():Bool {
		return false;
	}

	public static function flip(b:Bool):Bool {
		return !b;
	}

	public static function twice(x:Int):Int {
		if (true)
			x = x << 1;
		return x;
	}
}
