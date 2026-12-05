@:build(macros.AddToString.build())
class Item {
	public var name:String;

	public function new(name:String) {
		this.name = name;
	}

	public function same(other:Item):Bool {
		return name == other.name;
	}
}
