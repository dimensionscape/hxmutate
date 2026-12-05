package hxmutate.runner;

/**
	The options of `haxelib run hxmutate`. None are parsed yet: item A3 adds `--mutate` and
	`--list` here, and the error for an option hxmutate doesn't know. Whatever is parsed reaches
	the run in `Options`, so `Run.hx` and `Runner.run`'s signature don't change again.
**/
typedef Options = {}

class Cli {
	/** `args` is what the command line holds after the project folder haxelib appends. Ignored for now. **/
	public static function parse(args:Array<String>):Options {
		return {};
	}
}
