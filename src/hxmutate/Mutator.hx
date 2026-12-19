package hxmutate;

#if macro
import haxe.crypto.Sha1;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type.AbstractType;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.ModuleType;
import hxmutate.Manifest.ManifestFile;
import hxmutate.mutators.BlockStatement;
import hxmutate.mutators.BooleanLiteral;
import hxmutate.mutators.ConditionalExpression;
import hxmutate.mutators.Mutators;
import hxmutate.mutators.StringLiteral;
import sys.FileSystem;
import sys.io.File;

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
	static var globs:Array<String>;
	static var manifestPath:String;
	static var readsPath:Null<String>;
	static var fileCache:Map<String, String>;
	/** The mutators the build uses: `Mutators.all` less the ones `mutator.excludedMutations` names, and less those off unless asked for that `mutator.includedMutations` doesn't name. **/
	static var enabled:Array<String>;

	public static function apply():Void {
		var settingsPath = Context.definedValue("hxmutate_settings");
		if (settingsPath == null)
			Context.fatalError("hxmutate: -D hxmutate_settings=<file> is missing", Context.currentPos());
		var s = MutatorSettings.read(settingsPath);
		root = Paths.normalize(FileSystem.fullPath(s.root));
		globs = s.mutate;
		manifestPath = s.manifest;
		readsPath = s.reads;
		Guard.start(s.exclude);
		var off = s.excludedMutators == null ? [] : s.excludedMutators;
		var asked = s.includedMutators == null ? [] : s.includedMutators;
		enabled = [
			for (n in Mutators.all)
				if (off.indexOf(n) < 0 && (Mutators.offUnlessAsked.indexOf(n) < 0 || asked.indexOf(n) >= 0))
					n
		];
		fileCache = new Map();
		Compiler.addGlobalMetadata("", "@:build(hxmutate.Mutator.build())", true, true, false);
		Context.onAfterTyping(types -> {
			Guard.finish(manifestPath, compiledFiles(types));
			// A mutant's run with `--interp` compiles again: the build before it wrote the list.
			if (readsPath != null && !Guard.mutantRun())
				Reads.write(readsPath, [for (t in types) typePos(t)]);
		});
	}

	static function typePos(t:ModuleType):Position {
		return switch t {
			case TClassDecl(c): c.get().pos;
			case TEnumDecl(e): e.get().pos;
			case TTypeDecl(d): d.get().pos;
			case TAbstract(a): a.get().pos;
		}
	}

	/** The files of the project folder that the build compiled, with a hash of each. **/
	static function compiledFiles(types:Array<ModuleType>):Array<ManifestFile> {
		var rels = new Map<String, Bool>();
		function add(pos:Position):Void {
			var raw = Context.getPosInfos(pos).file;
			var full = try FileSystem.fullPath(raw) catch (_:Dynamic) null;
			var rel = full == null || !FileSystem.exists(full) ? null : Paths.relative(root, full);
			// Not hxmutate's own working folder: a build in it makes files of its own, new each time.
			if (rel != null && rel.endsWith(".hx") && !rel.startsWith(".hxmutate/") && !rel.startsWith(".hxmutate-"))
				rels.set(rel, true);
		}
		for (t in types)
			add(switch t {
				case TClassDecl(c): c.get().pos;
				case TEnumDecl(e): e.get().pos;
				case TTypeDecl(d): d.get().pos;
				case TAbstract(a): a.get().pos;
			});
		for (rel in Guard.filesWithMutants())
			rels.set(rel, true);
		var names = [for (rel in rels.keys()) rel];
		names.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return [for (rel in names) {file: rel, hash: Sha1.make(File.getBytes(root + "/" + rel)).toHex()}];
	}

	public static function build():Array<Field> {
		if (!Guard.started())
			return null;
		// Mutants belong to the test build only: this runs for the macro context too, when a macro uses a class.
		if (Context.defined("macro"))
			return null;
		var ref = Context.getLocalClass();
		if (ref == null)
			return null;
		var c = ref.get();
		if (c.isExtern || c.isInterface || (c.pack.length > 0 && c.pack[0] == "hxmutate"))
			return null;
		var fields = Context.getBuildFields();
		var allowed = allowedBy(c.meta.get(), enabled);
		var inAbstract = false;
		var abstractType:Null<AbstractType> = null;
		switch c.kind {
			case KAbstractImpl(a):
				inAbstract = true;
				abstractType = a.get();
				allowed = allowedBy(abstractType.meta.get(), allowed);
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
			Guard.enter(file, f.pos, ownerOf(c, abstractType, f.pos), f.name);
			switch f.kind {
				case FFun(fn):
					if (fn.expr != null) {
						BlockStatement.enter(fn.expr, has(f.access, AInline));
						// A constructor's body is left alone: it has fields to set and `super` to call.
						fn.expr = f.name == "new" ? walk(fn.expr, a, file) : BlockStatement.body({allowed: a, file: file}, fn.ret, fn.expr, x -> walk(x, a, file));
						changed = true;
					}
				case FVar(t, e):
					// An inline var, or a value of an enum abstract, must stay a constant.
					if (e != null && !inAbstract && !has(f.access, AInline)) {
						BlockStatement.enter(e);
						f.kind = FVar(t, walk(e, a, file));
						changed = true;
					}
				case FProp(get, set, t, e):
					if (e != null && !inAbstract && !has(f.access, AInline)) {
						BlockStatement.enter(e);
						f.kind = FProp(get, set, t, walk(e, a, file));
						changed = true;
					}
			}
			Guard.leave();
		}
		return changed ? fields : null;
	}

	/**
		The type a field belongs to, as `pack.Type`, for the mutant's id. A class a macro defines as a
		copy of another (`@:genericBuild`) has the name of the copy, but its fields are written in a
		file with another module: the field belongs to that module's type, the same in every copy.
	**/
	static function ownerOf(c:ClassType, abstractType:Null<AbstractType>, pos:Position):String {
		var name = abstractType != null ? abstractType.pack.concat([abstractType.name]) : c.pack.concat([c.name.endsWith("_Fields_") ? c.name.substr(0, c.name.length - 8) : c.name]);
		var module = moduleOfFile(Context.getPosInfos(pos).file);
		return module == null || module == c.module ? name.join(".") : module;
	}

	static var classPaths:Array<String>;

	/** The module that a source file is, by the class path it is in: `src/lime/app/Event.hx` is `lime.app.Event`. **/
	static function moduleOfFile(file:String):Null<String> {
		if (classPaths == null)
			classPaths = [
				for (p in Context.getClassPath())
					if (p != "")
						try Paths.normalize(FileSystem.fullPath(p)) catch (_:Dynamic) continue
			];
		var full = try Paths.normalize(FileSystem.fullPath(file)) catch (_:Dynamic) return null;
		var best:Null<String> = null;
		for (cp in classPaths) {
			var rel = Paths.relative(cp, full);
			if (rel != null && rel.endsWith(".hx") && (best == null || rel.length < best.length))
				best = rel;
		}
		return best == null ? null : best.substr(0, best.length - 3).split("/").join(".");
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
			if (rel != null && Glob.selected(globs, rel))
				result = rel;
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
			case EMeta(m, _) if (m.name == ":macro" || m.name == "macro" || m.name == Guard.GUARD_META):
				// A guard already made (code a macro copied, with its guards in it) is left as it is.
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
				at(EIf(ConditionalExpression.condition(site, c, true, w), BlockStatement.block(site, t, w), BlockStatement.block(site, f, w)));
			case ETernary(c, t, f):
				at(ETernary(ConditionalExpression.condition(site, c, true, w), w(t), w(f)));
			case EWhile(c, body, normal):
				// `true` would only make a loop that never ends.
				at(EWhile(ConditionalExpression.condition(site, c, false, w), BlockStatement.block(site, body, w), normal));
			case EFor(it, body):
				at(EFor(w(it), BlockStatement.block(site, body, w)));
			case ETry(body, catches):
				at(ETry(BlockStatement.block(site, body, w), [
					for (c in catches)
						{name: c.name, type: c.type, expr: BlockStatement.block(site, c.expr, w)}
				]));
			case EConst(CIdent(name)) if (name == "true" || name == "false"):
				var mutated = BooleanLiteral.literal(site, e, name);
				mutated == null ? e : mutated;
			case EConst(CString(s, _)):
				var mutated = StringLiteral.literal(site, e, s);
				mutated == null ? e : mutated;
			case ECall(target, args) if (StringLiteral.isTargetCode(target) && args.length > 0):
				// The target code stays a constant string; the other arguments are code like any other.
				at(ECall(w(target), [for (i in 0...args.length) i == 0 ? args[0] : w(args[i])]));
			case EUnop(OpNot, false, x):
				var x2 = w(x);
				var base = at(EUnop(OpNot, false, x2));
				var mutated = BooleanLiteral.negation(site, e, base, x, x2);
				mutated == null ? base : mutated;
			case EUnop(op, postfix, x):
				var x2 = w(x);
				var base = at(EUnop(op, postfix, x2));
				var mutated:Null<Expr> = null;
				for (rule in Mutators.unary) {
					mutated = rule(site, e, base, op, postfix, x, x2);
					if (mutated != null)
						break;
				}
				mutated == null ? base : mutated;
			case ESwitch(subject, cases, def):
				// Case values are patterns, not expressions: they stay as written.
				at(ESwitch(w(subject), [
					for (c in cases)
						{values: c.values, guard: w(c.guard), expr: w(c.expr)}
				], def == null ? null : w(def)));
			case EFunction(kind, fn):
				// Default values of arguments must stay constants. A local inline function is inline code too.
				var outer = BlockStatement.inInline;
				switch kind {
					case FNamed(_, true):
						BlockStatement.inInline = true;
					default:
				}
				var body = BlockStatement.body(site, fn.ret, fn.expr, w);
				BlockStatement.inInline = outer;
				at(EFunction(kind, {
					args: fn.args,
					ret: fn.ret,
					params: fn.params,
					expr: body
				}));
			default:
				ExprTools.map(e, w);
		}
	}
	#end
}
