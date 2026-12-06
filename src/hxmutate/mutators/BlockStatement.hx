package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import hxmutate.Guard;
import hxmutate.mutators.Mutators.Site;
#end

/**
	The statements of a block are taken out, leaving `{}`: the body of a function whose return type
	is written as `Void`, and the block of an `if`, an `else`, a `for`, a `while`, a `do … while`, a
	`try` and a `catch`. Left alone: an empty block, a constructor's body (the caller leaves it), the
	body of a function with any other return type or none written, and a block that assigns a variable
	declared without a value outside it, which the code after would use unassigned.
**/
class BlockStatement {
	public static inline var NAME = "BlockStatement";

	#if macro
	/** The variables the field being walked declares without a value. **/
	static var unassigned:Array<String> = [];

	/** Whether the code being walked is in an `inline` function. **/
	public static var inInline = false;

	/** The walk enters a field whose code is `code`; `isInline` when the field is an inline function. **/
	public static function enter(code:Null<Expr>, isInline = false):Void {
		inInline = isInline;
		unassigned = [];
		function collect(e:Expr):Void {
			if (e == null || e.expr == null)
				return;
			switch e.expr {
				case EVars(vars):
					for (v in vars)
						if (v.expr == null)
							unassigned.push(v.name);
						else
							collect(v.expr);
				default:
					ExprTools.iter(e, collect);
			}
		}
		collect(code);
	}

	/** A function's `body`: a block mutant when its return type `ret` is written as `Void`, else only walked. **/
	public static function body(site:Site, ret:Null<ComplexType>, body:Null<Expr>, walk:Expr->Expr):Null<Expr> {
		return isVoid(ret) ? block(site, body, walk) : walk(body);
	}

	/** A block of an `if`, an `else`, a loop, a `try` or a `catch`: walked, then guarded with `{}` when it may be. **/
	public static function block(site:Site, b:Null<Expr>, walk:Expr->Expr):Null<Expr> {
		if (b == null)
			return null;
		var b2 = walk(b);
		if (!Mutators.allows(site, NAME))
			return b2;
		return switch b.expr {
			// In an inline function a guarded `return` is no longer the function's last step, and Haxe can't inline it.
			case EBlock(statements) if (statements.length > 0 && !assignsOutside(b) && !(inInline && returns(b))):
				Guard.make(b, b2, NAME, [{make: p -> {expr: EBlock([]), pos: p}, text: "{}"}], site.file);
			default:
				b2;
		}
	}

	static function isVoid(t:Null<ComplexType>):Bool {
		return switch t {
			case TPath(p): p.pack.length == 0 && p.name == "Void" && p.sub == null && (p.params == null || p.params.length == 0);
			default: false;
		}
	}

	/** Whether `b` holds a `return` of its own function (one in a function inside it doesn't count). **/
	static function returns(b:Expr):Bool {
		var found = false;
		function scan(x:Expr):Void {
			if (found || x == null || x.expr == null)
				return;
			switch x.expr {
				case EReturn(_):
					found = true;
				case EFunction(_, _):
				default:
					ExprTools.iter(x, scan);
			}
		}
		scan(b);
		return found;
	}

	/** Whether block `b` assigns a variable the field declares without a value, and not in `b` itself. **/
	static function assignsOutside(b:Expr):Bool {
		if (unassigned.length == 0)
			return false;
		var inside:Array<String> = [];
		var found = false;
		function scan(x:Expr):Void {
			if (found || x == null || x.expr == null)
				return;
			switch x.expr {
				case EVars(vars):
					for (v in vars) {
						inside.push(v.name);
						scan(v.expr);
					}
				case EBinop(OpAssign | OpAssignOp(_), {expr: EConst(CIdent(name))}, value):
					if (unassigned.indexOf(name) >= 0 && inside.indexOf(name) < 0)
						found = true;
					else
						scan(value);
				default:
					ExprTools.iter(x, scan);
			}
		}
		scan(b);
		return found;
	}
	#end
}
