/** A value set in `__init__`, which runs before Haxe's own statics (Neko's `Math` among them) are ready. **/
class Early {
	public static var on:Bool;

	static function __init__():Void {
		on = Sys.args().length == 0;
	}
}
