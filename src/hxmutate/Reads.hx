package hxmutate;

import haxe.Json;
#if macro
import haxe.crypto.Sha1;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import sys.FileSystem;
import sys.io.File;
#end

using StringTools;

/** A file the compiler read: its path (absolute), size and modification time (milliseconds), and its SHA-1 where it was worth computing. A size of -1 is a file that wasn't there. **/
typedef Read = {
	f:String,
	s:Int,
	m:Float,
	?h:String
}

/**
	The files a build compiled, as the compiler read them (`hxmutate.md`, "Targets": a kept build is used
	again only when nothing it was made from has changed). The mutator writes the list as the build is typed,
	so it says what the compiler saw and not what the files are now; `Kept` checks it before the next run.
	The format is in `docs/formats.md`.
**/
class Reads {
	/** How a file is told apart from what it was: its size and time, then its hash when those differ. **/
	public static function stamp(path:String):Read {
		return try {
			var st = sys.FileSystem.stat(path);
			{f: path, s: st.size, m: st.mtime.getTime()};
		} catch (_:Dynamic) {
			{f: path, s: -1, m: 0.0};
		}
	}

	/** Whether the file at `r.f` is as `r` says: the same size and time, or the same bytes. **/
	public static function same(r:Read):Bool {
		var now = stamp(r.f);
		if (now.s == r.s && now.m == r.m)
			return true;
		if (r.s < 0 || now.s != r.s || r.h == null || r.h == "")
			return false;
		return try haxe.crypto.Sha1.make(sys.io.File.getBytes(r.f)).toHex() == r.h catch (_:Dynamic) false;
	}

	public static function read(path:String):Null<Array<Read>> {
		return try Json.parse(sys.io.File.getContent(path)) catch (_:Dynamic) null;
	}

	#if macro
	/**
		Writes the list: the file of each position, and the `import.hx` that could apply to it (a folder of a
		class path from the file's up to the class path's own; one that isn't there is listed too, as a file that must stay absent).
	**/
	public static function write(path:String, positions:Array<Position>):Void {
		var seen = new Map<String, Bool>();
		var out:Array<Read> = [];
		var classPath = [for (c in Context.getClassPath()) fullOrNull(c == "" ? "." : c)];
		function add(file:String, hash:Bool):Void {
			var key = Sys.systemName() == "Windows" ? file.toLowerCase() : file;
			if (seen.exists(key))
				return;
			seen.set(key, true);
			var r = stamp(file);
			// The standard library is told by the compiler's version; its files are compared by size and time only.
			if (r.s >= 0 && hash && file.indexOf("/std/") < 0)
				r.h = Sha1.make(File.getBytes(file)).toHex();
			out.push(r);
		}
		for (pos in positions) {
			var raw = Context.getPosInfos(pos).file;
			var full = fullOrNull(raw);
			if (full == null || !FileSystem.exists(full) || FileSystem.isDirectory(full))
				continue;
			add(full, true);
			var folder = haxe.io.Path.directory(full);
			for (c in classPath) {
				if (c == null || !(folder == c || folder.startsWith(c + "/")))
					continue;
				var at = folder;
				while (true) {
					add(at + "/import.hx", true);
					if (at == c || at.length <= c.length)
						break;
					at = haxe.io.Path.directory(at);
				}
			}
		}
		// Macros are typed in the macro context, so the target's types don't show them: every file of a class path counts, the standard library's apart.
		for (c in classPath)
			if (c != null && c.indexOf("/std/") < 0 && !c.endsWith("/std"))
				walk(c, f -> add(f, true));
		out.sort((a, b) -> a.f < b.f ? -1 : a.f > b.f ? 1 : 0);
		File.saveContent(path, Json.stringify(out));
	}

	/** Every `.hx` file under `folder`, but not in a folder whose name starts with `.` (hxmutate's working folders among them). **/
	static function walk(folder:String, each:String->Void):Void {
		var names = try FileSystem.readDirectory(folder) catch (_:Dynamic) return;
		for (n in names) {
			if (n.startsWith("."))
				continue;
			var p = folder + "/" + n;
			if (try FileSystem.isDirectory(p) catch (_:Dynamic) false)
				walk(p, each);
			else if (n.endsWith(".hx"))
				each(p);
		}
	}

	static function fullOrNull(p:String):Null<String> {
		return try Paths.normalize(FileSystem.fullPath(p)) catch (_:Dynamic) null;
	}
	#end
}
