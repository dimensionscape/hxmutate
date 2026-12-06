class Sums {
	/** Left alone: an inline variable stays a constant. **/
	static inline var SIZE = 2 * 3;

	public static function area(width:Int, height:Int):Int {
		return width * height;
	}

	public static function sum(a:Int, b:Int):Int {
		return a + b;
	}

	public static function gap(a:Int, b:Int):Int {
		return a - b;
	}

	public static function half(a:Float, b:Float):Float {
		return a / b;
	}

	public static function rest(a:Int, b:Int):Int {
		return a % b;
	}

	/** Left alone: a default value stays a constant. **/
	public static function scaled(n:Int, factor:Int = 2 * 3):Int {
		return n * factor;
	}

	/** Left alone: a `+` with a string literal joins strings. **/
	public static function tag(n:Int):String {
		return "id-" + n;
	}

	/** Left alone: an interpolated string joins strings too. **/
	public static function text(n:Int):String {
		return 'id-$n';
	}

	/** `name - n` does not type-check: a CompileError. **/
	public static function label(name:String, n:Int):String {
		return name + n;
	}

	public static function size():Int {
		return SIZE;
	}

	/** Left alone: a `+` with a string literal on the right joins strings too. **/
	public static function suffix(n:Int):String {
		return n + ".txt";
	}

	/** Left alone: metadata arguments stay as written. **/
	@:fixture(2 * 3)
	public static function marked():Int {
		return 6;
	}
}
