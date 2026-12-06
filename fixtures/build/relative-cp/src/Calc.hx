class Calc {
	public static function check(path:String):Bool {
		var valid = try {
			(path != null && path != "");
		} catch (e:Dynamic) {
			false;
		}

		if (!valid) {
			return false;
		}
		return true;
	}
}
