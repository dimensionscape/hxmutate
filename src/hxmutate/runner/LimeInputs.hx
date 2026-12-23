package hxmutate.runner;

import haxe.crypto.Md5;
import haxe.io.Path;
import hxmutate.Files;
import hxmutate.Paths;
import hxmutate.Reads;
import hxmutate.runner.Config.Settings;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	What a Lime build is made from besides the files the compiler reads (`Reads`), so that a Lime build can be kept
	between runs (`Kept`). `lime build` first writes, from the project file, everything it then compiles and runs: the hxml, the
	application's own Haxe files, the assets and the templates. `lime update` does that part alone, in a second or two, so
	hxmutate asks for it in a folder of its own and compares what it wrote. What it doesn't show is looked at directly:

	- the files that are only named in what it wrote: embedded assets, `-resource` files, the libraries;
	- what `lime build` itself takes from the libraries: native libraries, templates and dependencies;
	- the files the project file names for the last steps of the build, such as icons.

	A project with commands of its own (`<prebuild>`, `<postbuild>`) or modules has parts hxmutate can't know the
	sources of: there is no answer, and the build is made on every run.
**/
class LimeInputs {
	/** The folder of the working folder that `lime update` writes in; it is gone again when it has been read. **/
	static inline var UPDATE = "update";

	/** Longest `lime update`, in seconds. **/
	static inline var LIMIT = 600;

	/** The folders of a library that `lime build` takes files from. **/
	static final libraryFolders = ["ndll", "templates", "dependencies"];

	/** The files of a library that say what it brings, and Lime's own tools. **/
	static final libraryFiles = ["haxelib.json", "include.xml", "include.lime", "include.nmml", "extraParams.hxml", "run.n", "tools/tools.n"];

	/** One hash of all of it; null when hxmutate can't tell, and the build is then neither kept nor used again. **/
	public static function digest(cfg:Settings, runDir:String, workDir:String):Null<String> {
		for (a in cfg.lime.args)
			if (a == "-rebuild" || a == "--rebuild" || a == "-watch" || a == "--watch")
				return null;
		var folder = workDir + "/" + UPDATE;
		var found:Null<String> = null;
		try {
			var project = projectFile(cfg.lime.project, runDir);
			var own = project == null ? null : projectFiles(project, runDir);
			if (own != null) {
				Files.deleteAll(folder);
				var r = Exec.run("haxelib", Lime.update(cfg, folder), LIMIT, runDir, Setup.environment(cfg.env));
				if (!r.timedOut && r.code == 0)
					found = read(cfg, runDir, folder, own.concat(limeConfig(cfg)));
			}
		} catch (_:Dynamic) {
			// A file that can't be read now: no answer.
			found = null;
		}
		try Files.deleteAll(folder) catch (_:Dynamic) {}
		return found;
	}

	static function read(cfg:Settings, runDir:String, folder:String, files:Array<String>):Null<String> {
		var parts:Array<String> = [];
		var made = under(folder);
		if (made.length == 0)
			return null;
		var libs = ["lime"];
		if (Lime.native.indexOf(cfg.lime.target) >= 0)
			libs.push("hxcpp");
		var roots:Array<String> = [];
		for (f in made) {
			parts.push(f + " " + hash(f));
			if (f.endsWith(".hx"))
				// An embedded asset is only named: `@:file("assets/a.txt")`.
				for (s in strings(File.getContent(f)))
					addFile(files, s, runDir);
			else if (f.endsWith(".hxml"))
				for (l in Hxml.read(f)) {
					addFile(files, l.file, runDir);
					switch l.option {
						case "-resource", "--resource", "-r":
							var at = l.value.lastIndexOf("@");
							addFile(files, at > 0 ? l.value.substr(0, at) : l.value, runDir);
						case "-lib", "--library", "-L":
							if (libs.indexOf(l.value) < 0)
								libs.push(l.value);
						case "-cp", "-p", "--class-path":
							var root = libraryRoot(absolute(l.value, runDir));
							if (root != null && roots.indexOf(root) < 0)
								roots.push(root);
						default:
					}
				}
		}
		var versions = Kept.libraries(libs, runDir, cfg.env);
		if (versions == null)
			return null;
		parts.push(versions);
		for (f in files)
			parts.push(f + " " + hash(f));
		for (root in roots) {
			for (f in libraryFiles) {
				var p = root + "/" + f;
				if (!FileSystem.exists(p))
					continue;
				if (f.startsWith("include.") && commands.match(uncommented(File.getContent(p))))
					return null;
				parts.push(p + " " + hash(p));
			}
			// Hundreds of megabytes in Lime's own case: told by size and time.
			for (d in libraryFolders)
				for (f in under(root + "/" + d)) {
					var r = Reads.stamp(f);
					parts.push(f + " " + r.s + " " + r.m);
				}
		}
		return Md5.encode(parts.join("\n"));
	}

	/** The project file Lime reads: the one `lime.project` names, or the one Lime picks in a folder. Null when it would go by another name. **/
	public static function projectFile(named:Null<String>, runDir:String):Null<String> {
		var at = named == null ? runDir : absolute(named, runDir);
		if (!FileSystem.exists(at))
			return null;
		if (!FileSystem.isDirectory(at))
			return at;
		for (f in ["project.hxp", "project.lime", "project.xml", "project.nmml"])
			if (FileSystem.exists(at + "/" + f))
				return at + "/" + f;
		return null;
	}

	static final commands = ~/<(prebuild|postbuild)\b|\b(pre|post)BuildCallbacks\b/i;
	static final modules = ~/<module\b/i;
	/** A file or folder that `lime update` doesn't answer for, named in a way only Lime can work out. **/
	static final unknown = ~/<(include|icon|dependency|template|templatePath)\b[^>]*\b(path|name)\s*=\s*("[^"]*\$\{|'[^']*\$\{)/i;

	/**
		The project file and the files it and the project files it includes name, templates whole. Null when they have
		commands or modules of their own, or name a file in a way only Lime can work out.
	**/
	public static function projectFiles(project:String, runDir:String):Null<Array<String>> {
		var found = [project];
		var next = [project];
		while (next.length > 0) {
			var file = next.pop();
			var text = uncommented(File.getContent(file));
			if (commands.match(text) || modules.match(text) || unknown.match(text))
				return null;
			for (tag in tags(text))
				for (s in strings(tag.text))
					for (from in [Path.directory(file), runDir]) {
						var p = absolute(s, from);
						if (s.trim() == "" || !FileSystem.exists(p))
							continue;
						if (FileSystem.isDirectory(p)) {
							if (tag.name == "template" || tag.name == "templatepath")
								for (f in under(p))
									add(found, f);
							if (tag.name != "include")
								continue;
							var inside = [for (e in ["hxp", "lime", "nmml", "xml"]) if (FileSystem.exists(p + "/include." + e)) p + "/include." + e];
							if (inside.length == 0)
								continue;
							p = inside[0];
						}
						if (add(found, p) && (tag.name == "include" || p.endsWith(".hxp")))
							next.push(p);
					}
		}
		return found;
	}

	/** The tags of a project file with their attributes; a script (`.hxp`) is one piece with no name. **/
	static function tags(text:String):Array<{name:String, text:String}> {
		var list = [];
		var tag = ~/<([A-Za-z:]+)(\s[^>]*)>/;
		var rest = text;
		while (tag.match(rest)) {
			list.push({name: tag.matched(1).toLowerCase(), text: tag.matched(2)});
			rest = tag.matchedRight();
		}
		return list.length > 0 ? list : [{name: "", text: text}];
	}

	/** What the quoted strings of `text` hold. **/
	static function strings(text:String):Array<String> {
		var list = [];
		var quoted = ~/"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'/;
		var rest = text;
		while (quoted.match(rest)) {
			var s = quoted.matched(1) != null ? quoted.matched(1) : quoted.matched(2);
			// A name, not a text: long strings can't be paths.
			if (s.length < 1024 && s.indexOf("\n") < 0)
				list.push(s.replace("\\\\", "\\"));
			rest = quoted.matchedRight();
		}
		return list;
	}

	static function uncommented(text:String):String
		return ~/<!--[\s\S]*?-->/g.replace(text, "");

	/** The library a class path belongs to: the nearest folder, from it up, that has a `haxelib.json` or an `include.xml`. **/
	static function libraryRoot(folder:String):Null<String> {
		var at = folder.endsWith("/") ? folder.substr(0, folder.length - 1) : folder;
		for (_ in 0...4) {
			if (at == "" || at.indexOf("/") < 0)
				return null;
			if (FileSystem.exists(at + "/haxelib.json") || FileSystem.exists(at + "/include.xml"))
				return at;
			at = Path.directory(at);
		}
		return null;
	}

	/** The user's Lime settings (`lime config`): defines for every project. **/
	static function limeConfig(cfg:Settings):Array<String> {
		var named = cfg.env.exists("LIME_CONFIG") ? cfg.env.get("LIME_CONFIG") : Sys.getEnv("LIME_CONFIG");
		var home = Sys.getEnv(Sys.systemName() == "Windows" ? "USERPROFILE" : "HOME");
		var path = named != null && named != "" ? named : home == null ? null : home + "/.lime/config.xml";
		return path != null && FileSystem.exists(path) && !FileSystem.isDirectory(path) ? [Paths.normalize(path)] : [];
	}

	static function absolute(path:String, from:String):String
		return Paths.normalize(Path.isAbsolute(path) ? path : Path.normalize(from + "/" + path));

	static function addFile(files:Array<String>, name:String, from:String):Void {
		if (name.trim() == "")
			return;
		var p = absolute(name, from);
		if (FileSystem.exists(p) && !FileSystem.isDirectory(p))
			add(files, p);
	}

	static function add(files:Array<String>, path:String):Bool {
		if (files.indexOf(path) >= 0)
			return false;
		files.push(path);
		return true;
	}

	/** Every file under `folder`, in order; none when it isn't there. **/
	public static function under(folder:String, ?skip:String->Bool):Array<String> {
		var list:Array<String> = [];
		function walk(at:String):Void {
			for (f in FileSystem.readDirectory(at)) {
				var p = at + "/" + f;
				if (skip != null && skip(p))
					continue;
				if (FileSystem.isDirectory(p))
					walk(p);
				else
					list.push(p);
			}
		}
		if (FileSystem.exists(folder) && FileSystem.isDirectory(folder))
			walk(folder);
		list.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return list;
	}

	/** The MD5 of a file, a piece at a time (Neko does MD5 natively, and SHA-1 not). **/
	static function hash(path:String):String {
		var size = FileSystem.stat(path).size;
		if (size <= PIECE)
			return Md5.make(File.getBytes(path)).toHex();
		var pieces = [];
		var input = File.read(path);
		try {
			var left = size;
			while (left > 0) {
				var n = left < PIECE ? left : PIECE;
				pieces.push(Md5.make(input.read(n)).toHex());
				left -= n;
			}
		} catch (e:Dynamic) {
			input.close();
			throw e;
		}
		input.close();
		return Md5.encode(pieces.join(" "));
	}

	static inline var PIECE = 8 << 20;
}
