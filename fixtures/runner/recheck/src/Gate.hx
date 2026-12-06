@:noMutate("BlockStatement") class Gate {
	/** Does nothing as written. Its `false` is the mutant: it sleeps 2 seconds, then returns, so the test still passes. **/
	public static function nap():Void {
		if (false)
			Sys.sleep(2);
	}

	/** Does nothing as written. Its `false` is the mutant: it loops forever (an empty body would not: Neko drops it). **/
	public static function spin():Void {
		if (false)
			while (true) Sys.sleep(0.05);
	}
}
