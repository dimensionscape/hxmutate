package hxmutate;

#if macro
import haxe.io.Bytes;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.PositionTools;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.rt.Env;

/** One variant of an expression: how to build it at a position, and its text for the report. **/
typedef Variant = {
	make:Position->Expr,
	text:String
}

private typedef Made = {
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

/**
	Guards, and the list of what they guard. `Guard.make` wraps an expression in the switch for
	each of its variants and records the mutants; `Guard.finish` numbers them, embeds the table
	the runtime reads and writes the manifest. The mutators (in `mutators/`) decide what the
	variants are; this decides how they are written into the code and how they are named.
**/
class Guard {
	/** The file name in the position of a mutant's replacement: compiler errors there name the mutant. **/
	public static inline var MUTANT_FILE = "hxmutate-mutant";

	static var excluded:Map<String, Bool>;
	static var entries:Array<Made>;
	static var nextIndex = 0;
	static var written = false;

	/** Starts a build: `exclude` is the settings' list of keys to leave out. **/
	public static function start(exclude:Array<String>):Void {
		excluded = [for (k in exclude) k => true];
		entries = [];
	}

	public static function started():Bool {
		return entries != null;
	}

	/** Numbers the mutants by file, then position, and writes the manifest and the id table. **/
	public static function finish(manifestPath:String):Void {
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
		for (i in 0...entries.length) {
			var e = entries[i];
			table.push(e.excluded ? -1 : e.index);
			mutants.push({
				id: Std.string(i + 1),
				key: e.key,
				file: e.file,
				mutatorName: e.mutatorName,
				replacement: e.replacement,
				location: e.location,
				excluded: e.excluded
			});
		}
		Context.addResource(Env.IDS_RESOURCE, Bytes.ofString(table.join(",")));
		Manifest.write(manifestPath, mutants);
	}

	/**
		`(Active.is(i) ? variant_i : … : base)` for each variant not left out. `orig` is the
		unmutated expression: its position and text are the mutant's location.
	**/
	public static function make(orig:Expr, base:Expr, mutatorName:String, variants:Array<Variant>, file:String):Expr {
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
				var test = macro @:pos(orig.pos) hxmutate.rt.Active.is($v{made[k].index});
				result = {expr: ETernary(test, variant, result), pos: orig.pos};
			}
			k--;
		}
		return result == base ? base : {expr: EParenthesis(result), pos: orig.pos};
	}
}
#end
