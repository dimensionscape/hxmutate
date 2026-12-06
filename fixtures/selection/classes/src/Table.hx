class Table {
	/** Built while the program starts, before any test: its mutants are reached outside tests only. **/
	public static var squares:Array<Int> = build();

	static function build():Array<Int> {
		var out:Array<Int> = [];
		for (i in 0...5)
			if (i != 3)
				out.push(i * i);
		return out;
	}

	public static function at(i:Int):Int {
		return squares[i];
	}
}
