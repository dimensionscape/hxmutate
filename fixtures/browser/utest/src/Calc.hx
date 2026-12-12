class Calc {
	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	/** Its test checks one case only, so a change of `&&` survives. **/
	public static function both(a:Bool, b:Bool):Bool {
		return a && b;
	}

	/** The hxml builds JS, so the `js` define is set: this branch is typed and mutated. **/
	public static function isJs():Bool {
		#if js
		return true;
		#else
		return false;
		#end
	}

	/** A mutant that counts down never ends. **/
	public static function count(n:Int):Int {
		var i = 0;
		while (i < n)
			i++;
		return i;
	}

	/** No test calls it. **/
	public static function unused(x:Int):Bool {
		return x > 0;
	}
}
