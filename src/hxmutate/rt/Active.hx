package hxmutate.rt;

/**
	The runtime switch. Each mutant in a build is guarded by `Active.is(n)`, n its index in this
	build; `HXMUTATE_ACTIVE` names a mutant by its id (12 hex digits, in the report), and the
	build's `hxmutate_ids` resource maps ids to indices: `ID=INDEX,ID=INDEX,…`. With the variable
	unset or empty, or naming no mutant in the table, none is active and the build behaves as the
	unmutated source.

	Compiled into the user's tests and run before their statics exist: use `Sys`, files, arrays
	and strings, and nothing else (see `docs/formats.md`, "The runtime"). `Host` is these on
	every target, Node's `process` and `fs` on JS.
**/
@:keep
class Active {
	static var current:Null<Int>;

	public static function is(index:Int):Bool {
		if (current == null)
			current = load();
		if (Coverage.recording)
			Coverage.mark(index);
		return index == current;
	}

	static function load():Int {
		Coverage.init();
		var value = Host.getEnv(Env.ACTIVE);
		if (value == null || value == "")
			return -1;
		var table = haxe.Resource.getString(Env.IDS_RESOURCE);
		return table == null ? -1 : lookup(table, value);
	}

	/** The index `table` gives `id`, or -1 when it doesn't hold it. **/
	public static function lookup(table:String, id:String):Int {
		if (id == "")
			return -1;
		for (entry in table.split(",")) {
			var at = entry.indexOf("=");
			if (at > 0 && entry.substr(0, at) == id) {
				var index = Std.parseInt(entry.substr(at + 1));
				return index == null ? -1 : index;
			}
		}
		return -1;
	}
}
