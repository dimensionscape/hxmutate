class Words {
	/** Left alone: an inline variable stays a constant. **/
	static inline var TAG = "tag";

	public static function status():String {
		return "ready";
	}

	/** The empty string becomes `"hxmutate"`. **/
	public static function blank():String {
		return "";
	}

	/** A string with interpolation becomes `""` too. **/
	public static function id(n:Int):String {
		return 'id-$n';
	}

	public static function joined(n:Int):String {
		return "id-" + n;
	}

	/** Left alone: a `case` pattern stays as written. **/
	public static function code(s:String):Int {
		return switch s {
			case "a": 1;
			case "b": 2;
			default: 0;
		}
	}

	/** Left alone: a default value stays a constant. **/
	public static function greet(name:String = "world"):String {
		return name;
	}

	/** Left alone: metadata arguments stay as written. **/
	@:fixture("x")
	public static function marked():Int {
		return 1;
	}

	public static function tag():String {
		return TAG;
	}

	public static function lookup(m:Map<String, Int>):Int {
		return m["key"];
	}

	/** Left alone: the string of a call that writes target code must stay a constant. **/
	public static function nativeCode():String {
		return Syntax.code("a") + __cpp__("b");
	}

	/** The one mutant here: a string has none while StringLiteral is off. **/
	public static function on():Bool {
		return true;
	}

	static function __cpp__(code:String):String {
		return code;
	}
}