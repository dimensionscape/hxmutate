package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.mutators.Mutators.Site;
#end

/**
	`a += b` and `a -= b` swap, and so do the other compound assignments with their partner: `*=` and `/=`, `%=` and `*=`,
	`<<=` and `>>=`, `&=` and `|=`. A `+=` with a string literal on the right is left alone, and so are `*=` and `/=` with
	the literal `1` or `-1` on the right: both forms give the same value, so no test could kill the mutant.
**/
class AssignmentOperator {
	public static inline var NAME = "AssignmentOperator";

	#if macro
	public static function binary(site:Site, e:Expr, base:Expr, op:Binop, a:Expr, b:Expr, a2:Expr, b2:Expr):Null<Expr> {
		var variant = variantOf(op);
		if (variant == null || !Mutators.allows(site, NAME) || (isAddAssign(op) && Mutators.isString(b)) || (isScale(op) && isUnit(b)))
			return null;
		// Chain, not Order: `a` is assigned, so it can't be copied into a variable.
		return Guard.make(e, base, NAME, [{make: Mutators.binop(variant, a2, b2), text: Mutators.print(EBinop(variant, a, b), e.pos)}], site.file);
	}

	static function isScale(op:Binop):Bool {
		return switch op {
			case OpAssignOp(OpMult | OpDiv): true;
			default: false;
		}
	}

	/** Whether `e` is the literal `1` or `-1` (`1.0` too), in any parentheses: `*=` and `/=` give the same value with it. **/
	static function isUnit(e:Expr):Bool {
		return switch e.expr {
			case EParenthesis(inner): isUnit(inner);
			case EConst(CInt(s)): s == "1" || s == "-1";
			case EConst(CFloat(s)): s == "1.0" || s == "1." || s == "-1.0" || s == "-1.";
			case EUnop(OpNeg, false, inner):
				switch inner.expr {
					case EConst(CInt("1")), EConst(CFloat("1.0")), EConst(CFloat("1.")): true;
					default: false;
				}
			default: false;
		}
	}

	static function isAddAssign(op:Binop):Bool {
		return switch op {
			case OpAssignOp(OpAdd): true;
			default: false;
		}
	}

	static function variantOf(op:Binop):Null<Binop> {
		return switch op {
			case OpAssignOp(OpAdd): OpAssignOp(OpSub);
			case OpAssignOp(OpSub): OpAssignOp(OpAdd);
			case OpAssignOp(OpMult): OpAssignOp(OpDiv);
			case OpAssignOp(OpDiv): OpAssignOp(OpMult);
			case OpAssignOp(OpMod): OpAssignOp(OpMult);
			case OpAssignOp(OpShl): OpAssignOp(OpShr);
			case OpAssignOp(OpShr): OpAssignOp(OpShl);
			case OpAssignOp(OpAnd): OpAssignOp(OpOr);
			case OpAssignOp(OpOr): OpAssignOp(OpAnd);
			default: null;
		}
	}
	#end
}
