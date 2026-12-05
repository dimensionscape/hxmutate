/** Copied by a `@:genericBuild` macro for each type it is used with, like Lime's `Event<T>`. **/
#if !macro
@:genericBuild(macros.BoxMacro.build())
#end
class Box<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function isBig(n:Int):Bool {
		return n > 10;
	}

	public function limit(n:Int):Int {
		return n > 10 ? 10 : n;
	}
}
