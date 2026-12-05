package hxmutate.mutators;

#if macro
import haxe.macro.Expr;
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
#end

/**
	The mutators, one module each in this folder: its name, which is Stryker's name for the same
	change, and the rule the walk in `hxmutate.Mutator` calls for the kind of expression it handles.
	A new mutator is a new module here and a line in `all` (and in `binary`, if it takes an operator).
**/
class Mutators {
	public static final all:Array<String> = [
		EqualityOperator.NAME,
		LogicalOperator.NAME,
		ConditionalExpression.NAME,
		BooleanLiteral.NAME
	];

	#if macro
	/** The mutators that take `a op b`, tried in order: the first that gives a mutant wins. **/
	public static final binary:Array<BinaryRule> = [EqualityOperator.binary, LogicalOperator.binary];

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
	#end
}
