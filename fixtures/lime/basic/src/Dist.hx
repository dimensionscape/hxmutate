/** `a < b` on an abstract with its own `<` gives two mutants that don't type-check. **/
class Dist {
	public static function shorter(a:Meters, b:Meters):Bool {
		return a < b;
	}

	public static function same(a:Int, b:Int):Bool {
		return a == b;
	}
}
