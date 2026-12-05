package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.Guard.Form;
import hxmutate.mutators.Mutators.Site;
#end

/** `a == b`, `a != b`, `a < b`, `a <= b`, `a > b` and `a >= b` become the operators next to them. **/
class EqualityOperator {
	public static inline var NAME = "EqualityOperator";

	#if macro
	public static function binary(site:Site, e:Expr, base:Expr, op:Binop, a:Expr, b:Expr, a2:Expr, b2:Expr):Null<Expr> {
		var variants = variantsOf(op);
		if (variants == null || !Mutators.allows(site, NAME))
			return null;
		return Guard.make(e, base, NAME, [
			for (v in variants)
				{make: Mutators.binop(v, a2, b2), text: Mutators.print(EBinop(v, a, b), e.pos)}
		], site.file, op == OpEq || op == OpNotEq ? Form.Flip : Form.Order);
	}

	static function variantsOf(op:Binop):Null<Array<Binop>> {
		return switch op {
			case OpEq: [OpNotEq];
			case OpNotEq: [OpEq];
			case OpLt: [OpLte, OpGte];
			case OpLte: [OpLt, OpGt];
			case OpGt: [OpGte, OpLte];
			case OpGte: [OpGt, OpLt];
			default: null;
		}
	}
	#end
}
