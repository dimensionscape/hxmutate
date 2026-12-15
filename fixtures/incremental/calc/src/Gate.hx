class Gate {
	public static function open(level:Int, locked:Bool):Bool {
		return level > 2 && !locked;
	}
}
