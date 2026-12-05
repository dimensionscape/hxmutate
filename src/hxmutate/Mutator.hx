package hxmutate;

#if macro
import haxe.Json;
import haxe.io.Bytes;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.PositionTools;
import haxe.macro.Printer;
import haxe.macro.Type;
import sys.FileSystem;
import sys.io.File;

using StringTools;

private typedef Settings = {
	root:String,
	mutate:Array<String>,
	manifest:String,
	exclude:Array<String>
}

private typedef Entry = {
	index:Int,
	key:String,
	file:String,
	mutatorName:String,
	replacement:String,
	min:Int,
	max:Int,
	seq:Int,
	location:{start:{line:Int, column:Int}, end:{line:Int, column:Int}},
	excluded:Bool
}

private typedef Variant = {
	make:Position->Expr,
	text:String
}
#end

/**
	Puts every mutant into the build. `hxmutate.Mutator.apply()` runs as an init macro, reading
	the file `-D hxmutate_settings` names: the project root, the `mutate` globs, where to write
	the manifest, and the keys of mutants to leave out because they don't type-check.

	Each mutant's replacement carries a position whose file is `hxmutate-mutant[KEY]`, so a
	compiler error in it names the mutant and the runner can leave it out.
**/
class Mutator {
	#if macro
	public static inline var MUTANT_FILE = "hxmutate-mutant";

	static var root:String;
	static var globs:Array<EReg>;
	static var manifestPath:String;
	static var excluded:Map<String, Bool>;
	static var entries:Array<Entry>;
	static var nextIndex = 0;
	static var fileCache:Map<String, String>;
	static var written = false;
	static final printer = new Printer();

	public static function apply():Void {
		var settingsPath = Context.definedValue("hxmutate_settings");
		if (settingsPath == null)
			Context.fatalError("hxmutate: -D hxmutate_settings=<file> is missing", Context.currentPos());
		var s:Settings = Json.parse(File.getContent(settingsPath));
		root = Paths.normalize(FileSystem.fullPath(s.root));
		globs = [for (g in s.mutate) Glob.toEReg(g)];
		manifestPath = s.manifest;
		excluded = [for (k in s.exclude) k => true];
		entries = [];
		fileCache = new Map();
		Compiler.addGlobalMetadata("", "@:build(hxmutate.Mutator.build())", true, true, false);
		Context.onAfterTyping(_ -> finish());
	}

	/** Numbers the mutants by file, then position, and writes the manifest and the id table. **/
	static function finish():Void {
		if (written || entries == null)
			return;
		written = true;
		entries.sort((a, b) -> {
			if (a.file != b.file)
				return a.file < b.file ? -1 : 1;
			if (a.min != b.min)
				return a.min - b.min;
			if (a.max != b.max)
				return a.max - b.max;
			return a.seq - b.seq;
		});
		var table = [];
		var mutants = [];
		for (i in 0...entries.length) {
			var e = entries[i];
			table.push(e.excluded ? -1 : e.index);
			mutants.push({
				id: i + 1,
				key: e.key,
				file: e.file,
				mutatorName: e.mutatorName,
				replacement: e.replacement,
				location: e.location,
				excluded: e.excluded
			});
		}
		Context.addResource("hxmutate_ids", Bytes.ofString(table.join(",")));
		File.saveContent(manifestPath, Json.stringify({mutants: mutants}, null, "  "));
	}

	public static function build():Array<Field> {
		if (entries == null)
			return null;
		var ref = Context.getLocalClass();
		if (ref == null)
			return null;
		var c = ref.get();
		if (c.isExtern || c.isInterface || (c.pack.length > 0 && c.pack[0] == "hxmutate"))
			return null;
		var fields = Context.getBuildFields();
		var allowed = allowedBy(c.meta.get(), Mutators.all);
		var inAbstract = false;
		switch c.kind {
			case KAbstractImpl(a):
				inAbstract = true;
				allowed = allowedBy(a.get().meta.get(), allowed);
			default:
		}
		if (allowed.length == 0)
			return null;
		var changed = false;
		for (f in fields) {
			var file = matchedFile(f.pos);
			if (file == null)
				continue;
			var a = allowedBy(f.meta, allowed);
			if (a.length == 0 || has(f.access, AMacro))
				continue;
			switch f.kind {
				case FFun(fn):
					if (fn.expr != null) {
						fn.expr = walk(fn.expr, a, file);
						changed = true;
					}
				case FVar(t, e):
					// An inline var, or a value of an enum abstract, must stay a constant.
					if (e != null && !inAbstract && !has(f.access, AInline)) {
						f.kind = FVar(t, walk(e, a, file));
						changed = true;
					}
				case FProp(get, set, t, e):
					if (e != null && !inAbstract && !has(f.access, AInline)) {
						f.kind = FProp(get, set, t, walk(e, a, file));
						changed = true;
					}
			}
		}
		return changed ? fields : null;
	}

	static function has(access:Null<Array<Access>>, a:Access):Bool {
		return access != null && access.indexOf(a) >= 0;
	}

	/** The project-relative path of the file `pos` is in, when `mutate` matches it, else null. **/
	static function matchedFile(pos:Position):Null<String> {
		var file = Context.getPosInfos(pos).file;
		if (fileCache.exists(file))
			return fileCache.get(file);
		var result:Null<String> = null;
		if (!file.startsWith(MUTANT_FILE)) {
			var full = try FileSystem.fullPath(file) catch (_:Dynamic) null;
			var rel = full == null ? null : Paths.relative(root, full);
			if (rel != null)
				for (g in globs)
					if (g.match(rel)) {
						result = rel;
						break;
					}
		}
		fileCache.set(file, result);
		return result;
	}

	/** The mutators still allowed under `meta`'s `@:noMutate`, if it has one. **/
	static function allowedBy(meta:Null<Metadata>, current:Array<String>):Array<String> {
		if (meta == null)
			return current;
		for (m in meta) {
			if (m.name != ":noMutate")
				continue;
			if (m.params == null || m.params.length == 0)
				return [];
			var names = [];
			for (p in m.params)
				switch p.expr {
					case EConst(CString(s, _)) if (Mutators.all.indexOf(s) >= 0):
						names.push(s);
					case EConst(CString(s, _)):
						Context.error('@:noMutate: "$s" is not a mutator (they are ${Mutators.all.join(", ")})', p.pos);
					default:
						Context.error("@:noMutate takes mutator names as strings", p.pos);
				}
			current = [for (n in current) if (names.indexOf(n) < 0) n];
		}
		return current;
	}

	static function walk(e:Expr, allowed:Array<String>, file:String):Expr {
		// An empty `default:` is an Expr whose expr is null: nothing to mutate.
		if (e == null || e.expr == null)
			return e;
		function w(x:Expr):Expr
			return walk(x, allowed, file);
		inline function at(def:ExprDef):Expr
			return {expr: def, pos: e.pos};

		return switch e.expr {
			case EMeta(m, inner) if (m.name == ":noMutate"):
				var a = allowedBy([m], allowed);
				a.length == 0 ? e : at(EMeta(m, walk(inner, a, file)));
			case EMeta(m, _) if (m.name == ":macro" || m.name == "macro"):
				e;
			case EBinop(op, a, b):
				var a2 = w(a), b2 = w(b);
				var base = at(EBinop(op, a2, b2));
				var eq = equalityVariants(op);
				var logical = logicalVariant(op);
				if (eq != null && allowed.indexOf("EqualityOperator") >= 0)
					guard(e, base, "EqualityOperator", [
						for (v in eq)
							{make: binop(v, a2, b2), text: print(EBinop(v, a, b), e.pos)}
					], file);
				else if (logical != null && allowed.indexOf("LogicalOperator") >= 0)
					guard(e, base, "LogicalOperator", [{make: binop(logical, a2, b2), text: print(EBinop(logical, a, b), e.pos)}], file);
				else
					base;
			case EIf(c, t, f):
				at(EIf(condition(c, allowed, file, true), w(t), w(f)));
			case ETernary(c, t, f):
				at(ETernary(condition(c, allowed, file, true), w(t), w(f)));
			case EWhile(c, body, normal):
				// `true` would only make a loop that never ends.
				at(EWhile(condition(c, allowed, file, false), w(body), normal));
			case EConst(CIdent(name)) if ((name == "true" || name == "false") && allowed.indexOf("BooleanLiteral") >= 0):
				var flipped = name == "true" ? "false" : "true";
				guard(e, e, "BooleanLiteral", [{make: p -> {expr: EConst(CIdent(flipped)), pos: p}, text: flipped}], file);
			case EUnop(OpNot, false, x):
				var x2 = w(x);
				var base = at(EUnop(OpNot, false, x2));
				if (allowed.indexOf("BooleanLiteral") >= 0)
					guard(e, base, "BooleanLiteral", [{make: _ -> x2, text: print(x.expr, x.pos)}], file);
				else
					base;
			case ESwitch(subject, cases, def):
				// Case values are patterns, not expressions: they stay as written.
				at(ESwitch(w(subject), [
					for (c in cases)
						{values: c.values, guard: w(c.guard), expr: w(c.expr)}
				], def == null ? null : w(def)));
			case EFunction(kind, fn):
				// Default values of arguments must stay constants.
				at(EFunction(kind, {
					args: fn.args,
					ret: fn.ret,
					params: fn.params,
					expr: w(fn.expr)
				}));
			default:
				ExprTools.map(e, w);
		}
	}

	static function condition(c:Expr, allowed:Array<String>, file:String, withTrue:Bool):Expr {
		var c2 = walk(c, allowed, file);
		if (allowed.indexOf("ConditionalExpression") < 0)
			return c2;
		var variants:Array<Variant> = [];
		if (withTrue)
			variants.push({make: p -> {expr: EConst(CIdent("true")), pos: p}, text: "true"});
		variants.push({make: p -> {expr: EConst(CIdent("false")), pos: p}, text: "false"});
		return guard(c, c2, "ConditionalExpression", variants, file);
	}

	static function binop(op:Binop, a:Expr, b:Expr):Position->Expr {
		return p -> {expr: EBinop(op, a, b), pos: p};
	}

	static function equalityVariants(op:Binop):Null<Array<Binop>> {
		return switch op {
			case OpEq: [OpNotEq];
			case OpNotEq: [OpEq];
			case OpLt: [OpLte, OpGte];
			case OpLte: [OpLt, OpGt];
			case OpGt: [OpGte, OpLte];
			case OpGte: [OpGt, OpLt];
			default: null;
		}
	}

	static function logicalVariant(op:Binop):Null<Binop> {
		return switch op {
			case OpBoolAnd: OpBoolOr;
			case OpBoolOr: OpBoolAnd;
			default: null;
		}
	}

	static function print(def:ExprDef, pos:Position):String {
		return printer.printExpr({expr: def, pos: pos});
	}

	/**
		`(Active.is(i) ? variant_i : … : base)` for each variant not left out. `orig` is the
		unmutated expression: its position and text are the mutant's location.
	**/
	static function guard(orig:Expr, base:Expr, mutatorName:String, variants:Array<Variant>, file:String):Expr {
		var info = Context.getPosInfos(orig.pos);
		var loc = PositionTools.toLocation(orig.pos);
		var result = base;
		var made:Array<{index:Int, key:String}> = [];
		for (k in 0...variants.length) {
			var key = '$file|${info.min}|${info.max}|$mutatorName|$k';
			var isExcluded = excluded.exists(key);
			var index = isExcluded ? -1 : nextIndex++;
			entries.push({
				index: index,
				key: key,
				file: file,
				mutatorName: mutatorName,
				replacement: variants[k].text,
				min: info.min,
				max: info.max,
				seq: entries.length,
				location: {
					start: {line: loc.range.start.line, column: loc.range.start.character},
					end: {line: loc.range.end.line, column: loc.range.end.character}
				},
				excluded: isExcluded
			});
			made.push({index: index, key: key});
		}
		var k = variants.length - 1;
		while (k >= 0) {
			if (made[k].index >= 0) {
				var p = Context.makePosition({file: '$MUTANT_FILE[${made[k].key}]', min: 0, max: 0});
				var variant:Expr = {expr: EParenthesis(variants[k].make(p)), pos: p};
				var test = macro @:pos(orig.pos) hxmutate.Active.is($v{made[k].index});
				result = {expr: ETernary(test, variant, result), pos: orig.pos};
			}
			k--;
		}
		return result == base ? base : {expr: EParenthesis(result), pos: orig.pos};
	}
	#end
}
