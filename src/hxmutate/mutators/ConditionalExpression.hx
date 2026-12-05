package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.Guard.Variant;
import hxmutate.mutators.Mutators.Site;
#end

/** The condition of an `if`, a `while`, a `do … while` and a ternary becomes `true` or `false`. **/
class ConditionalExpression {
	public static inline var NAME = "ConditionalExpression";

	#if macro
	/**
		The walked condition `c`, guarded. `walk` walks an expression with the mutators still
		allowed here. `withTrue` is false for a loop's condition: `true` would only make it never end.
		A condition that is a literal gets no mutant here (BooleanLiteral changes it), and one that
		assigns a variable gets none either: the mutant would use the variable without assigning it.
	**/
	public static function condition(site:Site, c:Expr, withTrue:Bool, walk:Expr->Expr):Expr {
		// The `true` of a loop is left alone (BooleanLiteral too): with `false` the function may no longer compile.
		if (!withTrue && Mutators.isTrue(c))
			return c;
		var c2 = walk(c);
		if (!Mutators.allows(site, NAME) || Mutators.isLiteral(c) || Mutators.assigns(c))
			return c2;
		var variants:Array<Variant> = [];
		if (withTrue)
			variants.push({make: p -> {expr: EConst(CIdent("true")), pos: p}, text: "true"});
		variants.push({make: p -> {expr: EConst(CIdent("false")), pos: p}, text: "false"});
		return Guard.make(c, c2, NAME, variants, site.file);
	}
	#end
}
