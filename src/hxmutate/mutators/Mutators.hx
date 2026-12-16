package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Printer;

/** Where a mutator is looking: the mutators still allowed here, and the file's project-relative path. **/
typedef Site = {
	allowed:Array<String>,
	file:String
}

/**
	What the walk asks of a mutator for a binary operation `a op b`. `e` is the original, `base`
	the same with its operands already walked (`a2`, `b2`); `a` and `b` are the operands as written.
	Returns the guarded expression, or null when this mutator has no mutant for it.
**/
typedef BinaryRule = (site:Site, e:Expr, base:Expr, op:Binop, a:Expr, b:Expr, a2:Expr, b2:Expr) -> Null<Expr>;

/** What the walk asks of a mutator for `op x` (or `x op` when `postfix`). `x2` is `x` walked. **/
typedef UnaryRule = (site:Site, e:Expr, base:Expr, op:Unop, postfix:Bool, x:Expr, x2:Expr) -> Null<Expr>;
#end

/**
	The mutators, one module each in this folder: its name and the rule the walk in `hxmutate.Mutator` calls for the kind of expression it handles.
	A new mutator is a new module here and a line in `all` (and in `binary`, if it takes an operator).
**/
class Mutators {
	public static final all:Array<String> = [
		EqualityOperator.NAME,
		LogicalOperator.NAME,
		ConditionalExpression.NAME,
		BooleanLiteral.NAME,
		ArithmeticOperator.NAME,
		UnaryOperator.NAME,
		UpdateOperator.NAME,
		AssignmentOperator.NAME,
		BlockStatement.NAME,
		StringLiteral.NAME
	];

	/**
		The mutators that are off unless `mutator.includedMutations` asks for them (`mutators.md`, "Choosing
		mutators"). ArithmeticOperator: a `+` joining strings looks like one adding numbers, and its mutants don't compile.
		StringLiteral: in Lime it would change the name in each `CFFI.load` call, hundreds of mutants that every test kills at start-up.
	**/
	public static final offUnlessAsked:Array<String> = [ArithmeticOperator.NAME, StringLiteral.NAME];

	#if macro
	/** The mutators that take `a op b`, tried in order: the first that gives a mutant wins. **/
	public static final binary:Array<BinaryRule> = [EqualityOperator.binary, LogicalOperator.binary, ArithmeticOperator.binary, AssignmentOperator.binary];

	/** The mutators that take `op a` or `a op`, tried in order: the first that gives a mutant wins. **/
	public static final unary:Array<UnaryRule> = [UnaryOperator.unary, UpdateOperator.unary];

	static final printer = new Printer();

	public static function allows(site:Site, name:String):Bool {
		return site.allowed.indexOf(name) >= 0;
	}

	/** The text of a replacement, as the report shows it. **/
	public static function print(def:ExprDef, pos:Position):String {
		return printer.printExpr({expr: def, pos: pos});
	}

	public static function binop(op:Binop, a:Expr, b:Expr):Position->Expr {
		return p -> {expr: EBinop(op, a, b), pos: p};
	}

	/** Whether `e` is a string literal, in any parentheses. **/
	public static function isString(e:Expr):Bool {
		return switch e.expr {
			case EParenthesis(inner): isString(inner);
			case EConst(CString(_, _)): true;
			default: false;
		}
	}

	public static function unop(op:Unop, postfix:Bool, x:Expr):Position->Expr {
		return p -> {expr: EUnop(op, postfix, x), pos: p};
	}

	/** Whether `e` is the literal `true` (in any parentheses). **/
	public static function isTrue(e:Expr):Bool {
		return switch unparen(e).expr {
			case EConst(CIdent("true")): true;
			default: false;
		}
	}

	/** Whether `e` is the literal `true` or `false` (in any parentheses). **/
	public static function isLiteral(e:Expr):Bool {
		return switch unparen(e).expr {
			case EConst(CIdent("true")), EConst(CIdent("false")): true;
			default: false;
		}
	}

	/** Whether `e` assigns a variable anywhere in it: `=`, `op=`, `++` or `--`. **/
	public static function assigns(e:Expr):Bool {
		var found = false;
		function scan(x:Expr):Void {
			switch x.expr {
				case EBinop(OpAssign, _, _), EBinop(OpAssignOp(_), _, _), EUnop(OpIncrement, _, _), EUnop(OpDecrement, _, _):
					found = true;
				default:
					if (!found)
						ExprTools.iter(x, scan);
			}
		}
		scan(e);
		return found;
	}

	static function unparen(e:Expr):Expr {
		return switch e.expr {
			case EParenthesis(inner): unparen(inner);
			default: e;
		}
	}
	#end
}
