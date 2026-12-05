class Pick {
	public static function pick(x:Int):Int {
		var r = 0;
		if (x > 0)
			r = 1;
		switch (x) {
			case 1:
				r = 10;
			default:
		}
		return r;
	}
}
