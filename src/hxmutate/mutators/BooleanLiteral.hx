package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.Guard.Form;
import hxmutate.mutators.Mutators.Site;
#end

/** `true` becomes `false`, `false` becomes `true`, and `!x` becomes `x`. **/
class BooleanLiteral {
	public static inline var NAME = "BooleanLiteral";

	#if macro
	/** The literal `name` (`true` or `false`) in `e`, guarded; null when there is no mutant for it. **/
	public static function literal(site:Site, e:Expr, name:String):Null<Expr> {
		if ((name != "true" && name != "false") || !Mutators.allows(site, NAME))
			return null;
		var flipped = name == "true" ? "false" : "true";
		return Guard.make(e, e, NAME, [{make: p -> {expr: EConst(CIdent(flipped)), pos: p}, text: flipped}], site.file);
	}

	/** `!x` in `e`: `base` is it with `x` already walked (`x2`). Null when there is no mutant for it. **/
	public static function negation(site:Site, e:Expr, base:Expr, x:Expr, x2:Expr):Null<Expr> {
		if (!Mutators.allows(site, NAME))
			return null;
		return Guard.make(e, base, NAME, [{make: _ -> x2, text: Mutators.print(x.expr, x.pos)}], site.file, Form.Not);
	}
	#end
}
