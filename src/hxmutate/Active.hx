package hxmutate;

/**
	The runtime switch. Each mutant in a build is guarded by `Active.is(n)`, n its index in this
	build; `HXMUTATE_ACTIVE` names a mutant by its number in the report, and the build's
	`hxmutate_ids` resource maps those numbers to indices. With the variable unset or empty,
	no mutant is active and the build behaves as the unmutated source.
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
		var value = Sys.getEnv("HXMUTATE_ACTIVE");
		if (value == null || value == "")
			return -1;
		var number = Std.parseInt(value);
		var table = haxe.Resource.getString("hxmutate_ids");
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
