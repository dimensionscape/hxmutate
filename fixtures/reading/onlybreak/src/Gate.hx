/** Build a never imports it: its mutants are in build b only. **/
class Gate {
	public static function open(level:Int, locked:Bool):Bool {
		return level > 2 && !locked;
	}
}
