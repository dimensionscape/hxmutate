class Bad {
	public static function same(a:Int, b:Int):Bool {
		return a == b;
	}

	public static function oops():Int {
		return missing;
	}
}
