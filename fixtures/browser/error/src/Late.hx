class Late {
	public static function next(n:Int):Int {
		return n + 1;
	}

	/** Called by a timer: a mutant that makes it throw ends the run with an uncaught error, not a failed test. **/
	public static function check(n:Int):Void {
		if (next(n) != n + 1)
			throw "wrong next";
	}
}
