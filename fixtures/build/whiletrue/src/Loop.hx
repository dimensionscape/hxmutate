class Loop {
	public static function firstPositive(a:Array<Int>):Int {
		var i = 0;
		while (true) {
			if (a[i] > 0)
				return a[i];
			i++;
		}
	}

	public static function isZero(n:Int):Bool {
		return n == 0;
	}
}
