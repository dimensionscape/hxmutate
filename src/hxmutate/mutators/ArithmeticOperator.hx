package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.Guard.Form;
import hxmutate.mutators.Mutators.Site;
#end

/** `a + b`, `a - b`, `a * b`, `a / b` and `a % b` become the operators next to them. A `+` with a string literal is left alone. **/
class ArithmeticOperator {
	public static inline var NAME = "ArithmeticOperator";

	#if macro
	public static function binary(site:Site, e:Expr, base:Expr, op:Binop, a:Expr, b:Expr, a2:Expr, b2:Expr):Null<Expr> {
		var variant = variantOf(op);
		if (variant == null || !Mutators.allows(site, NAME) || (op == OpAdd && (isString(a) || isString(b))))
			return null;
		return Guard.make(e, base, NAME, [{make: Mutators.binop(variant, a2, b2), text: Mutators.print(EBinop(variant, a, b), e.pos)}], site.file, Form.Order);
	}

	static function variantOf(op:Binop):Null<Binop> {
		return switch op {
			case OpAdd: OpSub;
			case OpSub: OpAdd;
			case OpMult: OpDiv;
			case OpDiv: OpMult;
			case OpMod: OpMult;
			default: null;
		}
	}

	/** Whether `e` is a string literal, in any parentheses. **/
	static function isString(e:Expr):Bool {
		return switch e.expr {
			case EParenthesis(inner): isString(inner);
			case EConst(CString(_, _)): true;
			default: false;
		}
	}
	#end
}
