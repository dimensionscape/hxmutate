class Count {
	/** Counts up to `n`: a mutant that makes the exit test never true never ends. **/
	public static function upTo(n:Int):Int {
		var i = 0;
		while (true) {
			if (i >= n)
				break;
			i++;
		}
		return i;
	}
}
