class Steps {
	public static function up(n:Int):Int {
		var c = n;
		c++;
		return c;
	}

	public static function down(n:Int):Int {
		var c = n;
		c--;
		return c;
	}

	public static function upFirst(n:Int):Int {
		var c = n;
		++c;
		return c;
	}

	public static function downFirst(n:Int):Int {
		var c = n;
		--c;
		return c;
	}

	public static function taken(n:Int):Int {
		var c = n;
		var old = c++;
		return c;
	}
}
