package hxmutate.rt;

/**
	The runtime switch. Each mutant in a build is guarded by `Active.is(n)`, n its index in this
	build; `HXMUTATE_ACTIVE` names a mutant by its number in the report, and the build's
	`hxmutate_ids` resource maps those numbers to indices. With the variable unset or empty,
	no mutant is active and the build behaves as the unmutated source.

	Compiled into the user's tests and run before their statics exist: use `Sys`, files, arrays
	and strings, and nothing else (see `docs/formats.md`, "The runtime").
**/
@:keep
class Active {
	static var current:Null<Int>;

	public static function is(index:Int):Bool {
		if (current == null)
			current = load();
		return index == current;
	}

	static function load():Int {
		#if sys
		var value = Sys.getEnv(Env.ACTIVE);
		if (value == null || value == "")
			return -1;
		var number = Std.parseInt(value);
		var table = haxe.Resource.getString(Env.IDS_RESOURCE);
		if (number == null || table == null || table == "")
			return -1;
		var indices = table.split(",");
		if (number < 1 || number > indices.length)
			return -1;
		var index = Std.parseInt(indices[number - 1]);
		return index == null ? -1 : index;
		#else
		return -1;
		#end
	}
}
