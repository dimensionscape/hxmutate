package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.mutators.Mutators.Site;
#end

/** `a++` becomes `a--`, and `a--` becomes `a++`; the prefix forms `++a` and `--a` likewise. **/
class UpdateOperator {
	public static inline var NAME = "UpdateOperator";

	#if macro
	public static function unary(site:Site, e:Expr, base:Expr, op:Unop, postfix:Bool, x:Expr, x2:Expr):Null<Expr> {
		var variant:Null<Unop> = switch op {
			case OpIncrement: OpDecrement;
			case OpDecrement: OpIncrement;
			default: null;
		}
		if (variant == null || !Mutators.allows(site, NAME))
			return null;
		return Guard.make(e, base, NAME, [{make: Mutators.unop(variant, postfix, x2), text: Mutators.print(EUnop(variant, postfix, x), e.pos)}], site.file);
	}
	#end
}
