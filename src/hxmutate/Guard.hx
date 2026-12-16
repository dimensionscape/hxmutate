package hxmutate;

#if macro
import haxe.crypto.Sha1;
import haxe.io.Bytes;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.PositionTools;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.Manifest.ManifestFile;
import hxmutate.mutators.Mutators;
import hxmutate.rt.Env;
import sys.FileSystem;
import sys.io.File;

/** One variant of an expression: how to build it at a position, and its text for the report. **/
typedef Variant = {
	make:Position->Expr,
	text:String
}

/**
	How a guard is written, so that no operand of the code appears twice in it (`design.md`, "The
	mutator"). `Chain` is for variants that don't copy anything big: `is(n) ? v1 : is(m) ? v2 : base`.
	The others take what they need from `base`, the original operation with its operands already walked.
**/
enum Form {
	/** `is(n) ? v1 : is(m) ? v2 : base`. **/
	Chain;
	/** `a == b` and `a != b`, one variant: `(base) != is(n)`. **/
	Flip;
	/** `!x`, one variant: `(!x) != is(n)`. **/
	Not;
	/** `a && b` and `a || b`, one variant: `{ var t = a; (is(n) ? !t : t) ? b : t == true; }` (`t` and `!t` swapped for `||`). **/
	Short;
	/** `a < b` and the other three ordering operators: a chain, with the operands in variables when they hold guards. **/
	Order;
}

/** The field the walk is in: where it is, and what to call it. **/
private typedef FieldContext = {
	rawFile:String,
	min:Int,
	max:Int,
	file:String,
	type:String,
	name:String,
	first:Int,
	last:Int
}

private typedef Made = {
	index:Int,
	key:String,
	file:String,
	field:String,
	fieldFirst:Int,
	fieldLast:Int,
	mutatorName:String,
	original:String,
	replacement:String,
	min:Int,
	max:Int,
	seq:Int,
	location:{start:{line:Int, column:Int}, end:{line:Int, column:Int}},
	excluded:Bool
}

/**
	Guards, and the list of what they guard. `Guard.make` wraps an expression in the switch for
	each of its variants and records the mutants; `Guard.finish` numbers them, embeds the table
	the runtime reads and writes the manifest. The mutators (in `mutators/`) decide what the
	variants are; this decides how they are written into the code and how they are named.

	A mutant is a place in the source (file, start, end, mutator, variant). However many times the
	build compiles the code at a place, it has one mutant, and every copy tests the same number.
**/
class Guard {
	/** The file name in the position of a mutant's replacement: compiler errors there name the mutant. **/
	public static inline var MUTANT_FILE = "hxmutate-mutant";

	/** The metadata on a guard, so that code a macro copies with its guards isn't guarded twice. **/
	public static inline var GUARD_META = ":hxmutate";

	static inline var TEMP = "__hxm_t";
	static inline var LEFT = "__hxm_l";
	static inline var RIGHT = "__hxm_r";

	static var excluded:Map<String, Bool>;
	static var entries:Array<Made>;
	/** Place key => build index, for the places already made (-1: left out). **/
	static var places:Map<String, Int>;
	/** Index => the key that has it: no two mutants of a build have one number. **/
	static var taken:Map<Int, String>;
	/** A mutant's field and what it changes => how many of them the walk has made: tells equal ones apart, as `finish` does for ids. **/
	static var made:Map<String, Int>;
	static var written = false;
	static var field:Null<FieldContext>;

	/** Starts a build: `exclude` is the settings' list of keys to leave out. **/
	public static function start(exclude:Array<String>):Void {
		excluded = [for (k in exclude) k => true];
		entries = [];
		places = new Map();
		taken = new Map();
		made = new Map();
	}

	public static function started():Bool {
		return entries != null;
	}

	/**
		Whether this compile is a mutant's test run (`Env.ACTIVE` set), which with `--interp` compiles
		again, maybe on several workers at once. Such a compile leaves the shared files alone: the
		build before it wrote them, and two compiles writing one file at once can fail.
	**/
	public static function mutantRun():Bool {
		var active = Sys.getEnv(Env.ACTIVE);
		return active != null && active != "";
	}

	/**
		The walk enters a field: mutants are made only for code whose position is in this
		field's own file, between its start and its end. `file` is the project-relative path of
		`pos`'s file, `type` the type the field is declared in (`pack.Type`) and `name` the field.
	**/
	public static function enter(file:String, pos:Position, type:String, name:String):Void {
		var info = Context.getPosInfos(pos);
		var loc = PositionTools.toLocation(pos);
		field = {
			rawFile: info.file,
			min: info.min,
			max: info.max,
			file: file,
			type: type,
			name: name,
			first: loc.range.start.line,
			last: loc.range.end.line
		};
	}

	public static function leave():Void {
		field = null;
	}

	/** Whether `pos` is inside the field being walked: code that a macro wrote or brought has a position that isn't. **/
	static function inField(pos:Position):Bool {
		if (field == null)
			return false;
		var info = Context.getPosInfos(pos);
		return info.file == field.rawFile && info.min >= field.min && info.max <= field.max;
	}

	static var sourceLines = new Map<String, Array<String>>();
	static var holds = new Map<String, Bool>();

	static function squash(text:String):String {
		return ~/\s+/g.replace(text, "");
	}

	/**
		Whether the source text at `orig`'s position is `orig` (`precision.md`, "Only code the source holds"). Code that a
		macro wrote and gave a position of the user's has a position that is in the field and holds other code: the text
		there, parsed, is not the same expression. When the text can't be read, or has a character the columns may be
		counted differently for, the code is taken to be the source's (and so is a text with `#if` lines in it).
	**/
	static function holdsSource(orig:Expr):Bool {
		var info = Context.getPosInfos(orig.pos);
		var shown = Mutators.print(orig.expr, orig.pos);
		// The code too: a macro's block and the body it wraps have one position.
		var place = info.file + "|" + info.min + "|" + info.max + "|" + shown;
		var known = holds.get(place);
		if (known != null)
			return known;
		var result = true;
		try {
			var lines = sourceLines.get(info.file);
			if (lines == null) {
				lines = File.getContent(info.file).split("\r").join("").split("\n");
				sourceLines.set(info.file, lines);
			}
			var loc = PositionTools.toLocation(orig.pos);
			var s = loc.range.start, e = loc.range.end;
			var parts:Array<String> = [];
			for (n in s.line...e.line + 1) {
				var line = lines[n - 1];
				parts.push(line.substring(n == s.line ? s.character - 1 : 0, n == e.line ? e.character - 1 : line.length));
			}
			var text = parts.join("\n");
			// A text with `#if` lines in it holds both branches and doesn't parse as one expression: it can't be told.
			if (squash(text) != squash(shown) && !~/[^\x00-\x7f]/.match(lines[s.line - 1] + lines[e.line - 1]) && !~/(^|\s)#(if|elseif|else|end)(\s|\(|$)/m.match(text)) {
				var parsed = try Context.parse(text, orig.pos) catch (_:Dynamic) null;
				result = parsed != null && squash(Mutators.print(parsed.expr, orig.pos)) == squash(shown);
			}
		} catch (_:Dynamic) {}
		holds.set(place, result);
		return result;
	}

	/** The project-relative files that have mutants. **/
	public static function filesWithMutants():Array<String> {
		var seen = new Map<String, Bool>();
		for (e in entries)
			seen.set(e.file, true);
		return [for (f in seen.keys()) f];
	}

	/** Whether `e` holds a guard. **/
	public static function isGuarded(e:Expr):Bool {
		var found = false;
		function look(x:Expr):Void {
			if (found)
				return;
			switch x.expr {
				case EMeta({name: GUARD_META}, _):
					found = true;
				default:
					haxe.macro.ExprTools.iter(x, look);
			}
		}
		look(e);
		return found;
	}

	/** Numbers the mutants by file, then position, gives them their ids, and writes the manifest and the id table. **/
	public static function finish(manifestPath:String, files:Array<ManifestFile>):Void {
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
		var mutants:Array<ManifestEntry> = [];
		var sameBefore = new Map<String, Int>();
		var used = new Map<String, String>();
		for (e in entries) {
			var n = sameBefore.get(e.field + "\n" + e.mutatorName + "\n" + e.original + "\n" + e.replacement);
			if (n == null)
				n = 0;
			sameBefore.set(e.field + "\n" + e.mutatorName + "\n" + e.original + "\n" + e.replacement, n + 1);
			var id = Sha1.encode([e.file, e.field, e.mutatorName, e.original, e.replacement, Std.string(n)].join("\n")).substr(0, 12);
			if (used.exists(id))
				Context.fatalError('hxmutate: two mutants have the id $id (${used.get(id)} and ${e.key})', Context.currentPos());
			used.set(id, e.key);
			if (!e.excluded)
				table.push(id + "=" + e.index);
			mutants.push({
				id: id,
				index: e.index,
				key: e.key,
				file: e.file,
				mutatorName: e.mutatorName,
				replacement: e.replacement,
				original: e.original,
				location: e.location,
				excluded: e.excluded,
				fn: {name: e.field, first: e.fieldFirst, last: e.fieldLast}
			});
		}
		Context.addResource(Env.IDS_RESOURCE, Bytes.ofString(table.join(",")));
		// A mutant's run with `--interp` compiles again, on several workers at once: the build before it wrote the manifest.
		if (!mutantRun())
			Manifest.write(manifestPath, mutants, files);
	}

	/**
		The number of a mutant in the guards, `Active.is(INDEX)`. It comes from what the mutant is (its file,
		field, mutator and text, and how many equal ones the walk made before it), and not from how many
		mutants came before it: an edit to one function then changes the code of its own file only, and
		the C++ compiler has no other file to compile again (`targets.md`, "Building again"). Numbers are
		28 bits; two mutants with one number get the later one's next try.
	**/
	static function indexOf(key:String, parts:Array<String>):Int {
		var same = parts.join("\n");
		var n = made.get(same);
		if (n == null)
			n = 0;
		made.set(same, n + 1);
		var tries = 0;
		while (true) {
			var index = Std.parseInt("0x" + Sha1.encode(same + "
" + n + (tries == 0 ? "" : "
" + tries)).substr(0, 7));
			if (!taken.exists(index)) {
				taken.set(index, key);
				return index;
			}
			tries++;
		}
	}

	/**
		`orig` is the unmutated expression: its position and text are the mutant's, and `base` is it
		with its operands walked. Returns the code to compile in its place: `base` wrapped in the
		switch for each variant not left out, written as `form` says. Code that isn't in the field's
		own place is returned as it is.
	**/
	public static function make(orig:Expr, base:Expr, mutatorName:String, variants:Array<Variant>, file:String, form:Form = Chain):Expr {
		if (!inField(orig.pos) || !holdsSource(orig))
			return base;
		var info = Context.getPosInfos(orig.pos);
		var loc = PositionTools.toLocation(orig.pos);
		var original:Null<String> = null;
		var indices:Array<Int> = [];
		var keys:Array<String> = [];
		for (k in 0...variants.length) {
			var key = '$file|${info.min}|${info.max}|$mutatorName|$k';
			var index = places.get(key);
			if (index == null) {
				var isExcluded = excluded.exists(key);
				if (original == null)
					original = Mutators.print(orig.expr, orig.pos);
				index = isExcluded ? -1 : indexOf(key, [file, field.type + "." + field.name, mutatorName, original, variants[k].text]);
				places.set(key, index);
				entries.push({
					index: index,
					key: key,
					file: file,
					field: field.type + "." + field.name,
					fieldFirst: field.first,
					fieldLast: field.last,
					mutatorName: mutatorName,
					original: original,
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
			}
			indices.push(index);
			keys.push(key);
		}
		if (Lambda.fold(indices, (i, live) -> i >= 0 ? live + 1 : live, 0) == 0)
			return base;
		var guarded = switch form {
			case Flip if (variants.length == 1): flip(orig, base, indices[0]);
			case Not if (variants.length == 1): not(orig, base, indices[0]);
			case Short if (variants.length == 1): short(orig, base, indices[0]);
			case Order: order(orig, base, variants, indices, keys);
			default: chain(orig, base, variants, indices, keys);
		}
		return {expr: EMeta({name: GUARD_META, pos: orig.pos}, {expr: EParenthesis(guarded), pos: orig.pos}), pos: orig.pos};
	}

	static function isOn(pos:Position, index:Int):Expr {
		return macro @:pos(pos) hxmutate.rt.Active.is($v{index});
	}

	static function mutantPos(key:String):Position {
		return Context.makePosition({file: '$MUTANT_FILE[$key]', min: 0, max: 0});
	}

	static function chain(orig:Expr, base:Expr, variants:Array<Variant>, indices:Array<Int>, keys:Array<String>):Expr {
		var result = base;
		var k = variants.length - 1;
		while (k >= 0) {
			if (indices[k] >= 0) {
				var p = mutantPos(keys[k]);
				var variant:Expr = {expr: EParenthesis(variants[k].make(p)), pos: p};
				result = {expr: ETernary(isOn(orig.pos, indices[k]), variant, result), pos: orig.pos};
			}
			k--;
		}
		return result;
	}

	/** `(a == b) != is(n)`: the same operands, once. **/
	static function flip(orig:Expr, base:Expr, index:Int):Expr {
		return {expr: EBinop(OpNotEq, {expr: EParenthesis(base), pos: orig.pos}, isOn(orig.pos, index)), pos: orig.pos};
	}

	/**
		`(!x) != is(n)` for `!x`: with no mutant active it is `!x` itself, also when `x` is null (`x == false` is not,
		on the targets that start a Bool at null), and with the mutant active it is `x`.
	**/
	static function not(orig:Expr, base:Expr, index:Int):Expr {
		return switch base.expr {
			case EUnop(OpNot, false, _):
				{expr: EBinop(OpNotEq, {expr: EParenthesis(base), pos: orig.pos}, isOn(orig.pos, index)), pos: orig.pos};
			default:
				{expr: ETernary(isOn(orig.pos, index), base, base), pos: orig.pos};
		}
	}

	/**
		`{ var t = a; (is(n) ? !t : t) ? b : t == true; }` for `&&`, with `t` and `!t` swapped for `||`: both keep
		short-circuiting. With no mutant active the test is `t` (or `!t`) as the source has it, also when `t` is null:
		comparing `t` with `false` is not the same there, and `t == true` is the false that `null && b` gives.
	**/
	static function short(orig:Expr, base:Expr, index:Int):Expr {
		return switch base.expr {
			case EBinop(op = OpBoolAnd | OpBoolOr, a, b):
				var t:Expr = {expr: EConst(CIdent(TEMP)), pos: orig.pos};
				var notT:Expr = {expr: EUnop(OpNot, false, t), pos: orig.pos};
				var test:Expr = {expr: ETernary(isOn(orig.pos, index), op == OpBoolAnd ? notT : t, op == OpBoolAnd ? t : notT), pos: orig.pos};
				{
					expr: EBlock([
						{expr: EVars([{name: TEMP, type: null, expr: a, isFinal: false}]), pos: orig.pos},
						{expr: ETernary({expr: EParenthesis(test), pos: orig.pos}, b, {expr: EBinop(OpEq, t, {expr: EConst(CIdent("true")), pos: orig.pos}), pos: orig.pos}), pos: orig.pos}
					]),
					pos: orig.pos
				};
			default:
				base;
		}
	}

	/**
		`is(n) ? a <= b : is(m) ? a >= b : a < b`. Copying the operands three times is nothing when
		they hold no guards; when they do, both are evaluated into variables first, in the order the
		original evaluates them, except a literal, which keeps whatever type the comparison gives it.
	**/
	static function order(orig:Expr, base:Expr, variants:Array<Variant>, indices:Array<Int>, keys:Array<String>):Expr {
		var parts = switch base.expr {
			case EBinop(op, a, b): {op: op, a: a, b: b};
			default: null;
		}
		if (parts == null || !(isGuarded(parts.a) || isGuarded(parts.b)))
			return chain(orig, base, variants, indices, keys);
		function isLiteral(x:Expr):Bool
			return switch x.expr {
				case EConst(CIdent(_)) | EConst(CRegexp(_, _)): false;
				case EConst(_): true;
				default: false;
			}
		var vars:Array<Var> = [];
		function bind(name:String, x:Expr):Expr {
			if (isLiteral(x))
				return x;
			vars.push({name: name, type: null, expr: x, isFinal: false});
			return {expr: EConst(CIdent(name)), pos: orig.pos};
		}
		var l = bind(LEFT, parts.a);
		var r = bind(RIGHT, parts.b);
		var inner:Array<Variant> = [
			for (v in variants)
				{
					make: p -> switch v.make(p).expr {
						case EBinop(vop, _, _): {expr: EBinop(vop, l, r), pos: p};
						default: v.make(p);
					},
					text: v.text
				}
		];
		var body = chain(orig, {expr: EBinop(parts.op, l, r), pos: base.pos}, inner, indices, keys);
		return {expr: EBlock([{expr: EVars(vars), pos: orig.pos}, body]), pos: orig.pos};
	}
}
#end
