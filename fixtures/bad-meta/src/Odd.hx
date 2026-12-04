class Odd {
	@:noMutate("Nope")
	public static function same(a:Int, b:Int):Bool {
		return a == b;
	}
}
