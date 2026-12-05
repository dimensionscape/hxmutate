@:build(Strict.build())
class Guarded {
	public static function same(a:Int, b:Int):Bool {
		return a == b;
	}

	public static function sameAgain(a:Int, b:Int):Bool {
		return a == b;
	}
}
