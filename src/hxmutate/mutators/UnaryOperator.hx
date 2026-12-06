package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.mutators.Mutators.Site;
#end

/** `-a` and `~a` become `a`. A negative number written as a literal (`-1`) is left alone. **/
class UnaryOperator {
	public static inline var NAME = "UnaryOperator";

	#if macro
	public static function unary(site:Site, e:Expr, base:Expr, op:Unop, postfix:Bool, x:Expr, x2:Expr):Null<Expr> {
		if (postfix || (op != OpNeg && op != OpNegBits) || isNumber(x) || !Mutators.allows(site, NAME))
			return null;
		return Guard.make(e, base, NAME, [{make: _ -> x2, text: Mutators.print(x.expr, x.pos)}], site.file);
	}

	static function isNumber(e:Expr):Bool {
		return switch e.expr {
			case EConst(CInt(_, _)), EConst(CFloat(_, _)): true;
			default: false;
		}
	}
	#end
}
