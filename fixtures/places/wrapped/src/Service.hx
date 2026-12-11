
class Service implements Base {
	public static function limit(n:Int):Int {
		return n > 10 ? 10 : n;
	}

	public static function note(n:Int):Void {
		if (n > 0)
			Probe.entered += 0;
	}
}
