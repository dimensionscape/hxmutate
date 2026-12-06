class Signs {
	/** Left alone: an inline variable stays a constant. **/
	static inline var SIZE = 4;
	static inline var LOW = -SIZE;

	public static function flip(offset:Int):Int {
		return -offset;
	}

	public static function bits(mask:Int):Int {
		return ~mask;
	}

	/** Left alone: a negative number written as a literal. **/
	public static function floor():Int {
		return -1;
	}

	public static function low():Int {
		return LOW;
	}

	/** Left alone: metadata arguments stay as written. **/
	@:fixture(-SIZE)
	public static function marked():Int {
		return 6;
	}
}
