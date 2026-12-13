class Flags {
	/** Never assigned: null on the targets that don't start a static Bool at false (Neko, JS, Python). **/
	static var ready:Bool;

	public var seen:Null<Bool>;

	public function new() {}

	/** Starts up once, the way a lazy initialiser does: `ready` is null until it has run. **/
	public static function start():Int {
		var runs = 0;
		if (!ready) {
			ready = true;
			runs++;
		}
		if (!ready)
			runs += 10;
		return runs;
	}

	public function both(other:Bool):Bool {
		return seen && other;
	}

	public function either(other:Bool):Bool {
		return seen || other;
	}

	public function unseen():Bool {
		return !seen;
	}
}
