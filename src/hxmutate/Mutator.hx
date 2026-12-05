package hxmutate;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import hxmutate.mutators.BooleanLiteral;
import hxmutate.mutators.ConditionalExpression;
import hxmutate.mutators.Mutators;
import sys.FileSystem;

using StringTools;
#end

/**
	Puts every mutant into the build. `hxmutate.Mutator.apply()` runs as an init macro, reading
	the file `-D hxmutate_settings` names (see `MutatorSettings`): the project root, the `mutate`
	globs, where to write the manifest, and the keys of mutants to leave out because they don't
	type-check.

	This module walks the code and says where mutants may go. What each mutator changes is in
	`mutators/`; how a mutant is guarded, numbered and listed is in `Guard` and `Manifest`.

	Each mutant's replacement carries a position whose file is `hxmutate-mutant[KEY]`, so a
	compiler error in it names the mutant and the runner can leave it out.
**/
class Mutator {
	#if macro
	static var root:String;
	static var globs:Array<EReg>;
	static var manifestPath:String;
	static var fileCache:Map<String, String>;

	public static function apply():Void {
		var settingsPath = Context.definedValue("hxmutate_settings");
		if (settingsPath == null)
			Context.fatalError("hxmutate: -D hxmutate_settings=<file> is missing", Context.currentPos());
		var s = MutatorSettings.read(settingsPath);
		root = Paths.normalize(FileSystem.fullPath(s.root));
		globs = [for (g in s.mutate) Glob.toEReg(g)];
		manifestPath = s.manifest;
		Guard.start(s.exclude);
		fileCache = new Map();
		Compiler.addGlobalMetadata("", "@:build(hxmutate.Mutator.build())", true, true, false);
		Context.onAfterTyping(_ -> Guard.finish(manifestPath));
	}

	public static function build():Array<Field> {
		if (!Guard.started())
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
		if (!file.startsWith(Guard.MUTANT_FILE)) {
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
		var site = {allowed: allowed, file: file};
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
				var mutated:Null<Expr> = null;
				for (rule in Mutators.binary) {
					mutated = rule(site, e, base, op, a, b, a2, b2);
					if (mutated != null)
						break;
				}
				mutated == null ? base : mutated;
			case EIf(c, t, f):
				at(EIf(ConditionalExpression.condition(site, c, true, w), w(t), w(f)));
			case ETernary(c, t, f):
				at(ETernary(ConditionalExpression.condition(site, c, true, w), w(t), w(f)));
			case EWhile(c, body, normal):
				// `true` would only make a loop that never ends.
				at(EWhile(ConditionalExpression.condition(site, c, false, w), w(body), normal));
			case EConst(CIdent(name)) if (name == "true" || name == "false"):
				var mutated = BooleanLiteral.literal(site, e, name);
				mutated == null ? e : mutated;
			case EUnop(OpNot, false, x):
				var x2 = w(x);
				var base = at(EUnop(OpNot, false, x2));
				var mutated = BooleanLiteral.negation(site, e, base, x, x2);
				mutated == null ? base : mutated;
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
	#end
}
