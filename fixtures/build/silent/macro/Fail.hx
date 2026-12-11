import haxe.macro.Context;

/**
	Fails after typing, naming no file with mutants, when the build holds the mutants of more than one file: no one
	file breaks it, so the ladder can't place it. A build of one file passes.
**/
class Fail {
	public static function check() {
		Context.onAfterTyping(_ -> {
			var settings = Context.definedValue("hxmutate_settings");
			if (settings == null)
				return;
			var mutate:Array<String> = haxe.Json.parse(sys.io.File.getContent(settings)).mutate;
			if (mutate.length > 1 || (mutate.length == 1 && mutate[0].indexOf("*") >= 0))
				Context.fatalError("something after typing broke", Context.makePosition({file: "macro/Fail.hx", min: 0, max: 0}));
		});
	}
}
