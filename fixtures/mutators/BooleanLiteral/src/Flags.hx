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
}
