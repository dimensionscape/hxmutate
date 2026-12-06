class Note {
	public static function line(name:String, n:Int):String {
		var s = name + " " + n;
		if (n > 0)
			return s;
		return name;
	}
}
