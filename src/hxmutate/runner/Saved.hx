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
	/** The results by build and id, shared by the views of one run (`scope`). **/
	var state:{found:Map<String, Dynamic>, count:Int};
	/** The build a view is of (`builds.md`); empty for a project of one build. **/
	var build:String;

	/** How many results are saved (with several builds, one per mutant and build). **/
	public var count(get, never):Int;

	function get_count():Int
		return state.count;

	function new(path:String, ?state:{found:Map<String, Dynamic>, count:Int}, build = "") {
		this.path = path;
		this.state = state == null ? {found: new Map(), count: 0} : state;
		this.build = build;
	}

	/** The same results, seen as those of the build `name`: its mutants' results are kept apart from the other builds'. **/
	public function scope(name:Null<String>):Saved {
		return new Saved(path, state, name == null ? "" : name);
	}

	function key(id:String):String
		return build == "" ? id : build + "	" + id;

	/** The saved result of mutant `id` in this build, or null. **/
	public function get(id:String):Null<Dynamic>
		return state.found.get(key(id));

	/**
		The saved results to use for this run. A stopped run's results are kept when everything is as
		it was; else, or with `--fresh`, the file starts again with this run's first line. `decided` is
		how many of the `total` mutants have a status with no test run. Says what it does when
		there was something to continue.
	**/
	public static function open(workDir:String, dir:String, options:Null<Options>, files:Array<ManifestFile>, decided:Int, total:Int, print:String->Void, ?already:Saved->Int):Saved {
		var s = new Saved(workDir + "/" + FILE);
		var now = first(dir, options, files);
		var old = options != null && options.fresh ? null : s.read();
		if (old != null && s.count > 0) {
			var why = differs(old, now);
			if (why == null) {
				print('hxmutate: continuing: ${already == null ? decided + s.count : already(s)} of $total mutants already have results');
				return s;
			}
			print('hxmutate: starting over: $why');
		}
		s.state.found = new Map();
		s.state.count = 0;
		File.saveContent(s.path, Json.stringify(now) + "\n");
		return s;
	}

	public function has(id:String):Bool
		return state.found.exists(key(id));

	/** Puts the saved result of the mutant into `r`. **/
	public function apply(r:MutantResult):Void {
		var o = state.found.get(key(r.id));
		r.status = o.status;
		if (o.statusReason != null)
			r.statusReason = o.statusReason;
		if (o.duration != null)
			r.duration = o.duration;
		if (o.killedBy != null)
			r.killedBy = o.killedBy;
		else if (o.confirmedBy != null)
			r.endedIn = o.confirmedBy;
	}

	/** Whether the saved result of mutant `id` is a kill whose test's class hadn't run again under load when the run stopped (`Load.classRounds`). **/
	public function isConfirmed(id:String):Bool {
		var o = get(id);
		return o != null && o.confirmedBy != null;
	}

	/**
		Saves the result of a mutant that has finished. A later one for the same id replaces the earlier. `confirmedBy` is the
		test that killed it twice under load, whose class is still to run again: a run that is continued does that.
	**/
	public function add(r:MutantResult, ?confirmedBy:String):Void {
		var o:Dynamic = {id: r.id, status: r.status};
		if (build != "")
			o.build = build;
		if (r.statusReason != null)
			o.statusReason = r.statusReason;
		if (r.duration != null)
			o.duration = r.duration;
		if (r.killedBy != null)
			o.killedBy = r.killedBy;
		if (confirmedBy != null)
			o.confirmedBy = confirmedBy;
		var out = File.append(path);
		out.writeString(Json.stringify(o) + "\n");
		out.close();
		if (!state.found.exists(key(r.id)))
			state.count++;
		state.found.set(key(r.id), o);
	}

	/**
		Takes the working folder away except the saved results and the kept build (`Kept`) (and the C++ folder of a native Lime build, see `Lime.cppFolders`): for a run that fails, or has no
		results of its own to save (`--list`, `--only`). A finished run removes the whole folder.
	**/
	public static function clean(workDir:String):Void {
		if (!FileSystem.exists(workDir))
			return;
		var kept = false;
		var cpp = Lime.cppFolders(workDir).concat(Kept.folders(workDir));
		for (f in FileSystem.readDirectory(workDir)) {
			var p = workDir + "/" + f;
			if (f == FILE || f == Incremental.FILE || f == Kept.DIR)
				kept = true;
			else
				hxmutate.Files.deleteExcept(p, cpp);
		}
		if (!kept)
			hxmutate.Files.deleteExcept(workDir, cpp);
	}

	/** What a run has to be the same as, to be continued. **/
	static function first(dir:String, options:Null<Options>, files:Array<ManifestFile>):Dynamic {
		var config = try Sha1.encode(File.getContent(Config.path(dir))) catch (_:Dynamic) "";
		var o:Options = options == null ? {} : options;
		return {
			saved: 1,
			version: Version.VERSION,
			config: config,
			options: Json.stringify({mutate: o.mutate, tests: o.tests, only: o.only, shard: o.shard}),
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
				var k = o.build == null ? o.id : o.build + "	" + o.id;
				if (!state.found.exists(k))
					state.count++;
				state.found.set(k, o);
			}
		}
		return head;
	}
}
