package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.mutators.Mutators.Site;
#end

/**
	`a += b` and `a -= b` swap, and so do the other compound assignments with their partner: `*=` and `/=`, `%=` and `*=`,
	`<<=` and `>>=`, `&=` and `|=`. A `+=` with a string literal on the right is left alone.
**/
class AssignmentOperator {
	public static inline var NAME = "AssignmentOperator";

	#if macro
	public static function binary(site:Site, e:Expr, base:Expr, op:Binop, a:Expr, b:Expr, a2:Expr, b2:Expr):Null<Expr> {
		var variant = variantOf(op);
		if (variant == null || !Mutators.allows(site, NAME) || (isAddAssign(op) && Mutators.isString(b)))
			return null;
		// Chain, not Order: `a` is assigned, so it can't be copied into a variable.
		return Guard.make(e, base, NAME, [{make: Mutators.binop(variant, a2, b2), text: Mutators.print(EBinop(variant, a, b), e.pos)}], site.file);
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
