@:noMutate("BlockStatement") class Branch {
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
			count = next(count);
			go = again;
		}
		return count;
	}

	public static function forever(n:Int):Int {
		while (true)
			return n;
	}

	public static function assigned(again:Bool):Int {
		var ok:Bool;
		if ((ok = again))
			return 1;
		return 0;
	}

	/** Counts up without an operator: UpdateOperator and ArithmeticOperator would find mutants here. **/
	static function next(n:Int):Int {
		return [1, 2, 3, 4, 5][n];
	}
}
