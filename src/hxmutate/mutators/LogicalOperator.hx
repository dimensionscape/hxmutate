package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.Guard.Form;
import hxmutate.mutators.Mutators.Site;
#end

/** `a && b` becomes `a || b`, and `a || b` becomes `a && b`. **/
class LogicalOperator {
	public static inline var NAME = "LogicalOperator";

	#if macro
	public static function binary(site:Site, e:Expr, base:Expr, op:Binop, a:Expr, b:Expr, a2:Expr, b2:Expr):Null<Expr> {
		var variant = variantOf(op);
		// When `b` assigns a variable, the mutant would use the variable without assigning it.
		if (variant == null || !Mutators.allows(site, NAME) || Mutators.assigns(b))
			return null;
		return Guard.make(e, base, NAME, [{make: Mutators.binop(variant, a2, b2), text: Mutators.print(EBinop(variant, a, b), e.pos)}], site.file, Form.Short);
	}

	static function variantOf(op:Binop):Null<Binop> {
		return switch op {
			case OpBoolAnd: OpBoolOr;
			case OpBoolOr: OpBoolAnd;
			default: null;
		}
	}
	#end
}
