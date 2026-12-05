class Lines {
	var items:Array<String>;
	var at = 0;

	public function new(items:Array<String>) {
		this.items = items;
	}

	function next():Null<String> {
		return at < items.length ? items[at++] : null;
	}

	public function total():Int {
		var n = 0;
		var record:String;
		while ((record = next()) != null)
			n += record.length;
		return n;
	}

	public function isEmpty():Bool {
		return items.length == 0;
	}
}
