/** Uses `Box` with two types: the macro copies `Box` for each, with this file's position. **/
class Holder {
	public var ints:Box<Int>;
	public var strings:Box<String>;

	public function new() {
		ints = new Box<Int>(5);
		strings = new Box<String>("x");
	}
}
