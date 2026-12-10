package hxmutate.runner;

import haxe.Json;
import haxe.crypto.Sha1;
import hxmutate.Manifest.ManifestFile;
import hxmutate.Version;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Report.MutantResult;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	Results saved as the mutants finish, so a stopped run can be continued (`workers.md`, "Continuing
	a stopped run"; the format is in `docs/formats.md`). One file in the working folder: a first line
	that says what the run was (hxmutate's version, `hxmutate.json`, the options that choose mutants
	or tests, the files the build compiled), then a line per result, appended and closed at once.
	A last line with no line break is a write that didn't finish: it is dropped.
**/
class Saved {
	public static inline var FILE = "saved.jsonl";

	var path:String;
	var found:Map<String, Dynamic> = new Map();

	/** How many mutants have a saved result. **/
	public var count(default, null) = 0;

	function new(path:String) {
		this.path = path;
	}

	/**
		The saved results to use for this run. A stopped run's results are kept when everything is as
		it was; else, or with `--fresh`, the file starts again with this run's first line. `decided` is
		how many of the `total` mutants have a status with no test run. Says what it does when
		there was something to continue.
	**/
	public static function open(workDir:String, dir:String, options:Null<Options>, files:Array<ManifestFile>, decided:Int, total:Int, print:String->Void):Saved {
		var s = new Saved(workDir + "/" + FILE);
		var now = first(dir, options, files);
		var old = options != null && options.fresh ? null : s.read();
		if (old != null && s.count > 0) {
			var why = differs(old, now);
			if (why == null) {
				print('hxmutate: continuing: ${decided + s.count} of $total mutants already have results');
				return s;
			}
			print('hxmutate: starting over: $why');
		}
		s.found = new Map();
		s.count = 0;
		File.saveContent(s.path, Json.stringify(now) + "\n");
		return s;
	}

	public function has(id:String):Bool
		return found.exists(id);

	/** Puts the saved result of the mutant into `r`. **/
	public function apply(r:MutantResult):Void {
		var o = found.get(r.id);
		r.status = o.status;
		if (o.statusReason != null)
			r.statusReason = o.statusReason;
		if (o.duration != null)
			r.duration = o.duration;
		if (o.killedBy != null)
			r.killedBy = o.killedBy;
	}

	/** Saves the result of a mutant that has finished. A later one for the same id replaces the earlier. **/
	public function add(r:MutantResult):Void {
		var o:Dynamic = {id: r.id, status: r.status};
		if (r.statusReason != null)
			o.statusReason = r.statusReason;
		if (r.duration != null)
			o.duration = r.duration;
		if (r.killedBy != null)
			o.killedBy = r.killedBy;
		var out = File.append(path);
		out.writeString(Json.stringify(o) + "\n");
		out.close();
		if (!found.exists(r.id))
			count++;
		found.set(r.id, o);
	}

	/**
		Takes the working folder away except the saved results (and the C++ folder of a native Lime build, see `Lime.cppFolders`): for a run that fails, or has no
		results of its own to save (`--list`, `--only`). A finished run removes the whole folder.
	**/
	public static function clean(workDir:String):Void {
		if (!FileSystem.exists(workDir))
			return;
		var kept = false;
		var cpp = Lime.cppFolders(workDir);
		for (f in FileSystem.readDirectory(workDir)) {
			var p = workDir + "/" + f;
			if (f == FILE)
				kept = true;
			else
				hxmutate.Files.deleteExcept(p, cpp);
		}
		if (!kept)
			hxmutate.Files.deleteExcept(workDir, cpp);
	}

	/** What a run has to be the same as, to be continued. **/
	static function first(dir:String, options:Null<Options>, files:Array<ManifestFile>):Dynamic {
		var config = try Sha1.encode(File.getContent(dir + "/" + Config.FILE)) catch (_:Dynamic) "";
		var o:Options = options == null ? {} : options;
		return {
			saved: 1,
			version: Version.VERSION,
			config: config,
			options: Json.stringify({mutate: o.mutate, tests: o.tests, only: o.only}),
			files: [for (f in files) {file: f.file, hash: f.hash}]
		};
	}

	/** Why the saved run isn't this one, or null. **/
	static function differs(old:Dynamic, now:Dynamic):Null<String> {
		if (old.saved != now.saved || old.version != now.version)
			return "hxmutate's version changed since the stopped run";
		if (old.config != now.config)
			return '${Config.FILE} changed since the stopped run';
		if (old.options != now.options)
			return "the options on the command line changed since the stopped run";
		var was = new Map<String, String>();
		for (f in (old.files : Array<Dynamic>))
			was.set(f.file, f.hash);
		for (f in (now.files : Array<Dynamic>)) {
			if (!was.exists(f.file))
				return '${f.file} is in the test build now, and wasn\'t in the stopped run';
			if (was.get(f.file) != f.hash)
				return '${f.file} changed since the stopped run';
			was.remove(f.file);
		}
		for (f in was.keys())
			return '$f is not in the test build now, and was in the stopped run';
		return null;
	}

	/** Reads the file into `found`: its first line, or null when there is none or it can't be read. **/
	function read():Null<Dynamic> {
		if (!FileSystem.exists(path))
			return null;
		var text = try File.getContent(path) catch (_:Dynamic) return null;
		var lines = text.split("\n");
		lines.pop(); // what follows the last line break: nothing, or a write that didn't finish
		if (lines.length == 0)
			return null;
		var head:Dynamic = try Json.parse(lines[0]) catch (_:Dynamic) return null;
		if (head == null || head.saved == null || head.files == null)
			return null;
		for (i in 1...lines.length) {
			var o:Dynamic = try Json.parse(lines[i]) catch (_:Dynamic) continue;
			if (o != null && o.id != null && o.status != null) {
				if (!found.exists(o.id))
					count++;
				found.set(o.id, o);
			}
		}
		return head;
	}
}
