abstract Meters(Int) from Int {
	@:op(A < B) function lt(other:Meters):Bool {
		return this < (cast other : Int);
	}
}
