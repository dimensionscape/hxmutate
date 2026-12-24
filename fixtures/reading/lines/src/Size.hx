class Size {
	public static function of(name:String):Int {
		var n = 10;
		n += switch (name) {
			case "small": 1;
			default: 5;
		}
		return n;
	}

	/** The mutant with `-=` doesn't type-check. **/
	public static function label(name:String):String {
		var s = "size ";
		s += switch (name) {
			case "small": "S";
			default: "L";
		}
		return s;
	}

	/** The mutant with `+=` never ends, and is run again alone. **/
	public static function countDown(from:Int):Int {
		var steps = 0;
		while (from > 0) {
			from -= switch (steps) {
				case 0: 1;
				default: 2;
			}
			steps++;
		}
		return steps;
	}
}
