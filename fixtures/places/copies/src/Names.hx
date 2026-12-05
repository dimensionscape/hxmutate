/** Only a macro uses this: it is compiled in the macro context, never in the test build. **/
class Names {
	public static function suffix(n:Int):String {
		return n > 3 ? "s" : "";
	}
}
