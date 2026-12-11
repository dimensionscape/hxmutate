import haxe.macro.Context;
import haxe.macro.Expr;

/** Wraps every method body, and gives the code it writes the position of the body. **/
class Wrap {
	public static function build():Array<Field> {
		var fields = Context.getBuildFields();
		for (f in fields)
			switch f.kind {
				case FFun(fn) if (fn.expr != null):
					var body = fn.expr;
					fn.expr = macro @:pos(body.pos) {
						if (Probe.enabled == true)
							Probe.enter();
						$body;
					};
				default:
			}
		return fields;
	}
}
