class Probe {
	public static var enabled = true;
	public static var entered = 0;

	public static function enter():Void {
		entered++;
	}
}
