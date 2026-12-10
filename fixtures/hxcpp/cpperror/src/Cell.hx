/**
	An id that C++ compares by its own code. `<=` calls a function nobody wrote, so Haxe accepts
	code that compares two cells with `<=` and the C++ compiler does not.
**/
abstract Cell(Int) from Int to Int {
	@:op(A < B) static inline function below(a:Cell, b:Cell):Bool {
		return untyped __cpp__("({0} < {1})", a, b);
	}

	@:op(A <= B) static inline function belowOrSame(a:Cell, b:Cell):Bool {
		return untyped __cpp__("hxm_not_written({0}, {1})", a, b);
	}

	@:op(A >= B) static inline function aboveOrSame(a:Cell, b:Cell):Bool {
		return untyped __cpp__("({0} >= {1})", a, b);
	}
}
