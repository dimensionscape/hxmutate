class Main {
	static function big(n:Int):Bool {
		return n > 100;
	}

	static function main() {
		// The C++ here is the project's own mistake: no mutant is in it.
		untyped __cpp__("hxm_not_written()");
		Sys.exit(big(3) ? 1 : 0);
	}
}
