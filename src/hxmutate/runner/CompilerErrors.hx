package hxmutate.runner;

/** Finds compiler errors that are in a mutant's replacement, by the position the Mutator gave it. **/
class CompilerErrors {
	/** Mutant key => the first error message in it. **/
	public static function inMutants(output:String):Map<String, String> {
		var found = new Map<String, String>();
		var re = ~/hxmutate-mutant\[([^\]]+)\]:\d+: [^:]*: (.*)/;
		for (line in output.split("\n")) {
			if (re.match(StringTools.trim(line))) {
				var key = re.matched(1);
				if (!found.exists(key))
					found.set(key, StringTools.trim(re.matched(2)));
			}
		}
		return found;
	}
}
