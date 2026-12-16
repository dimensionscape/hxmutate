package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import hxmutate.Guard;
import hxmutate.mutators.Mutators.Site;
#end

/**
	A string that isn't empty becomes `""`, and `""` becomes `"hxmutate"`. A string with interpolation
	(`'id-$n'`) is not empty, so it becomes `""` too. Off unless `mutator.includedMutations` asks for it.
**/
class StringLiteral {
	public static inline var NAME = "StringLiteral";

	#if macro
	/** The string `s` in `e`, guarded; null when there is no mutant for it. **/
	public static function literal(site:Site, e:Expr, s:String):Null<Expr> {
		if (!Mutators.allows(site, NAME))
			return null;
		var replacement = s == "" ? "hxmutate" : "";
		return Guard.make(e, e, NAME, [{make: p -> {expr: EConst(CString(replacement, DoubleQuotes)), pos: p}, text: '"$replacement"'}], site.file);
	}

	/**
		Whether a call is target code that has to be a constant string: `untyped __js__("...")`, `__cpp__`
		and the other `__target__` functions, and `Syntax.code("...")` (`js.Syntax`, `cs.Syntax` and the
		like). The first argument of such a call is left as written: a guard in its place would not compile.
	**/
	public static function isTargetCode(target:Expr):Bool {
		return switch target.expr {
			case EConst(CIdent(name)): isIntrinsic(name);
			case EField(inner, name): isIntrinsic(name) || ((name == "code" || name == "plainCode") && endsWithSyntax(inner));
			case EParenthesis(inner), EMeta(_, inner), ECast(inner, _): isTargetCode(inner);
			default: false;
		}
	}

	static function isIntrinsic(name:String):Bool {
		return name.length > 4 && StringTools.startsWith(name, "__") && StringTools.endsWith(name, "__");
	}

	static function endsWithSyntax(e:Expr):Bool {
		return switch e.expr {
			case EConst(CIdent(name)): name == "Syntax";
			case EField(_, name): name == "Syntax";
			default: false;
		}
	}
	#end
}
