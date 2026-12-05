class Branch {
	public static function pick(flag:Bool):Int {
		if (flag)
			return 1;
		return 0;
	}

	public static function word(flag:Bool):String {
		return flag ? "yes" : "no";
	}

	public static function loop(go:Bool, again:Bool):Int {
		var count = 0;
		while (go) {
			count++;
			go = again;
		}
		return count;
	}
}
