import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Printer;

/**
	A build macro that refuses a function that holds a mutant (hxmutate's own build runs first, so it
	sees the guards), at the function's own position: an error the compiler reports away from the mutant,
	whatever the mutators' rules are.
**/
class Strict {
	public static function build():Array<Field> {
		var fields = Context.getBuildFields();
		for (f in fields)
			switch f.kind {
				case FFun(fn) if (fn.expr != null && new Printer().printExpr(fn.expr).indexOf("hxmutate.rt.Active") >= 0):
					Context.error("this function can't hold a mutant", f.pos);
				default:
			}
		return fields;
	}
}
