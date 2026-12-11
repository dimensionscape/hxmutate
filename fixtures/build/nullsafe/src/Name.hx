@:nullSafety
class Name {
	public static function len(s:Null<String>, max:Int):Int {
		if (s != null)
			return s.length > max ? max : s.length;
		return 0;
	}

	public static function blank(s:String):Bool {
		return s == "";
	}
}
