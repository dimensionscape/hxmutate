import haxe.macro.Expr;

class Opt {
	public static macro function flag(e:ExprOf<Bool>):Expr {
		var on = haxe.macro.ExprTools.getValue(e);
		return macro $v{on ? 1 : 0};
	}
}
