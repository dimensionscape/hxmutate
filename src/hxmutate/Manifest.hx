package hxmutate;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** The function a mutant is in: `pack.Type.field`, and the lines of its own `file`, from 1, inclusive. **/
typedef ManifestFunction = {
	name:String,
	first:Int,
	last:Int
}

/** One mutant, as the mutator lists it for the runner. See `docs/formats.md`. **/
typedef ManifestEntry = {
	/** The mutant's name in the report and in `HXMUTATE_ACTIVE`: 12 hex digits made from the source. **/
	id:String,
	/** The mutant's number in the build (`Active.is(INDEX)`), the one the coverage file marks; made from the mutant, not counted; -1 when it was left out. **/
	index:Int,
	/** `FILE|START|END|MUTATOR|N`: names the mutant in compiler errors and in the settings' `exclude`. **/
	key:String,
	/** Relative to the project folder, with forward slashes. **/
	file:String,
	mutatorName:String,
	replacement:String,
	/** The code the mutant replaces, as the compiler had it (the #if branch that was compiled): what the report shows when the source text at the location holds #if lines. **/
	?original:String,
	location:{start:{line:Int, column:Int}, end:{line:Int, column:Int}},
	/** True when the settings left it out: it is reported as `CompileError`. **/
	excluded:Bool,
	/** The field it is in. It is `"function"` in the file (a keyword here); null in a manifest written without it. **/
	?fn:ManifestFunction
}

/** A source file the build compiled: project-relative, with the SHA-1 of its bytes. **/
typedef ManifestFile = {
	file:String,
	hash:String
}

typedef ManifestData = {
	mutants:Array<ManifestEntry>,
	/** Every source file of the project folder that the build compiled. Null in a manifest written without it. **/
	files:Null<Array<ManifestFile>>
}

/**
	The entries a run has read, by id. Builds of one run that share sources list the same mutants: an entry
	that is the same as one already read is that one, so many builds hold each mutant once.
**/
class EntryPool {
	var seen = new Map<String, ManifestEntry>();

	public function new() {}

	/** `e`, or the entry already read that has all of `e`'s fields. **/
	public function share(e:ManifestEntry):ManifestEntry {
		var p = seen.get(e.id);
		if (p == null) {
			seen.set(e.id, e);
			return e;
		}
		return same(p, e) ? p : e;
	}

	static function same(a:ManifestEntry, b:ManifestEntry):Bool {
		if (a.index != b.index || a.key != b.key || a.file != b.file || a.mutatorName != b.mutatorName || a.replacement != b.replacement || a.original != b.original
			|| a.excluded != b.excluded)
			return false;
		var x = a.location, y = b.location;
		if (x.start.line != y.start.line || x.start.column != y.start.column || x.end.line != y.end.line || x.end.column != y.end.column)
			return false;
		if (a.fn == null || b.fn == null)
			return a.fn == b.fn;
		return a.fn.name == b.fn.name && a.fn.first == b.fn.first && a.fn.last == b.fn.last;
	}
}

/** The manifest: every mutant in the build, in the order they are run and reported. **/
class Manifest {
	public static function write(path:String, mutants:Array<ManifestEntry>, ?files:Array<ManifestFile>):Void {
		var list:Array<Dynamic> = [];
		for (m in mutants) {
			var o:Dynamic = {};
			for (f in Reflect.fields(m))
				if (f != "fn")
					Reflect.setField(o, f, Reflect.field(m, f));
			if (m.fn != null)
				Reflect.setField(o, "function", m.fn);
			list.push(o);
		}
		File.saveContent(path, Json.stringify({mutants: list, files: files == null ? [] : files}, null, "  "));
	}

	/** The mutants, or null when the mutator wrote no manifest. **/
	public static function read(path:String, ?pool:EntryPool):Null<Array<ManifestEntry>> {
		var data = readData(path, pool);
		return data == null ? null : data.mutants;
	}

	/** The mutants and the files, or null when the mutator wrote no manifest. With a `pool`, a mutant that an earlier read had, the same, is that entry, not a copy. **/
	public static function readData(path:String, ?pool:EntryPool):Null<ManifestData> {
		if (!FileSystem.exists(path))
			return null;
		var json:Dynamic = Json.parse(File.getContent(path));
		var mutants:Array<ManifestEntry> = json.mutants;
		for (i in 0...mutants.length) {
			var m = mutants[i];
			m.fn = Reflect.field(m, "function");
			if (pool != null)
				mutants[i] = pool.share(m);
		}
		return {mutants: mutants, files: json.files};
	}

	public static function delete(path:String):Void {
		Files.delete(path);
	}

	/**
		How many files in `root` that the `mutate` patterns match are not in `compiled`, the build's
		list (`ManifestData.files`). A folder or file whose name starts with `.` is not looked into.
	**/
	public static function notInBuild(root:String, mutate:Array<String>, compiled:Array<ManifestFile>):Int {
		return filesNotInBuild(root, mutate, compiled).length;
	}

	/** The files `notInBuild` counts, sorted. **/
	public static function filesNotInBuild(root:String, mutate:Array<String>, compiled:Array<ManifestFile>):Array<String> {
		var windows = Sys.systemName() == "Windows";
		function fold(s:String):String
			return windows ? s.toLowerCase() : s;
		var inBuild = [for (f in compiled) fold(f.file) => true];
		var outside = [for (r in matching(root, mutate)) if (!inBuild.exists(fold(r))) r];
		outside.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return outside;
	}

	/** The summary lines for files outside the build: the count, then up to ten files, then how many more. `where` is "the test build" or "any test build". **/
	public static function outsideLines(files:Array<String>, where:String):Array<String> {
		if (files.length == 0)
			return [];
		if (files.length == 1)
			return ['hxmutate: 1 file matches mutate but is not in $where: ${files[0]}'];
		var lines = ['hxmutate: ${files.length} files match mutate but are not in $where'];
		for (f in files.slice(0, 10))
			lines.push("  " + f);
		if (files.length > 10)
			lines.push('  and ${files.length - 10} more');
		return lines;
	}

	/**
		The files under `root` that the `mutate` patterns match, relative to it. Only the folders a
		pattern can reach are looked into (`walkRoots`), and a folder or file whose name starts with
		`.` is not. An entry that can't be read, such as one past the system's longest path, is passed by.
	**/
	public static function matching(root:String, mutate:Array<String>):Array<String> {
		var found:Array<String> = [];
		function walk(rel:String):Void {
			var names = try FileSystem.readDirectory(rel == "" ? root : root + "/" + rel) catch (_:Dynamic) return;
			for (name in names) {
				if (name.startsWith("."))
					continue;
				var r = rel == "" ? name : rel + "/" + name;
				var folder = try FileSystem.isDirectory(root + "/" + r) catch (_:Dynamic) continue;
				if (folder)
					walk(r);
				else if (Glob.selected(mutate, r))
					found.push(r);
			}
		}
		for (start in walkRoots(mutate))
			if (start == "" || (try FileSystem.isDirectory(root + "/" + start) catch (_:Dynamic) false))
				walk(start);
		return found;
	}

	/** The patterns of `mutate`, as written, that match no file under `root`: a `!` pattern is asked of the files the patterns reach. **/
	public static function unmatched(root:String, mutate:Array<String>):Array<String> {
		var files = matching(root, [for (g in mutate) Glob.bare(g)]);
		return [for (g in mutate) if (!Lambda.exists(files, f -> Glob.matches(Glob.bare(g), f))) g];
	}

	/** `hxmutate: warning: "!src/Macro.hx" in mutate matches no file` **/
	public static function unmatchedWarning(pattern:String):String {
		return 'hxmutate: warning: "$pattern" in mutate matches no file';
	}

	/**
		The folders a walk for the `mutate` patterns starts from: each pattern's folders before its
		first wildcard (`src/lime/tools/Asset.hx` gives `src/lime/tools`, `src/**` gives `src`, `*.hx`
		the whole root, ""), less any inside another.
	**/
	public static function walkRoots(mutate:Array<String>):Array<String> {
		var roots:Array<String> = [];
		for (g in mutate) {
			if (Glob.isExclusion(g))
				continue;
			var parts = g.split("\\").join("/").split("/");
			var fixed:Array<String> = [];
			for (i in 0...parts.length - 1) {
				if (~/[*?\[\]{}]/.match(parts[i]))
					break;
				fixed.push(parts[i]);
			}
			roots.push(fixed.join("/"));
		}
		roots.sort((a, b) -> a.length - b.length);
		var kept:Array<String> = [];
		for (r in roots)
			if (!Lambda.exists(kept, k -> k == "" || r == k || r.startsWith(k + "/")))
				kept.push(r);
		return kept;
	}
}
