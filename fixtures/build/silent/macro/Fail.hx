import haxe.macro.Context;

/** Fails after typing, naming no file with mutants, whenever hxmutate was asked to mutate something: the case the ladder can't place. **/
class Fail {
	public static function check() {
		Context.onAfterTyping(_ -> {
			var settings = Context.definedValue("hxmutate_settings");
			if (settings != null && haxe.Json.parse(sys.io.File.getContent(settings)).mutate.length > 0)
				Context.fatalError("something after typing broke", Context.makePosition({file: "macro/Fail.hx", min: 0, max: 0}));
		});
	}
}
