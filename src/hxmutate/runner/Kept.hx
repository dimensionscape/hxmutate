package hxmutate.runner;

import haxe.Json;
import haxe.crypto.Sha1;
import hxmutate.Files;
import hxmutate.Manifest;
import hxmutate.Reads;
import hxmutate.Reads.Read;
import hxmutate.UtestHook;
import hxmutate.Version;
import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.PlanData;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	The build kept between runs (`hxmutate.md`, "Targets"). A build is kept in `kept/` of its working folder as
	soon as it is made, with what the next run needs to use it: the manifest, the settings file (with the mutants
	left out), the `framework` file, the mutants that were left out and why, and `kept.json`, which says what the
	build was made from. The next run uses it again when all of that is as it was:

	- the key: hxmutate's version and its source files, the Haxe compiler's version, the compiler's command line and
	  environment, the settings the mutator reads, the text of the hxml files and of the `-resource` files;
	- every file the compiler read (`Reads`), the standard library and files outside the project included;
	- the build's output file, as hxmutate left it: the same size and time.

	A Lime build is made from more than that, which `LimeInputs` finds, and its output is a folder (`Lime.built`), which
	stays in the working folder with what is kept. When anything is in doubt the build is made again. The format
	is in `docs/formats.md`.
**/
class Kept {
	/** The folder of the working folder that holds a kept build; it stays when the working folder is cleaned. **/
	public static inline var DIR = "kept";

	static inline var RECORD = "kept.json";
	static inline var FORMAT = 1;
	static var haxeVersion:Null<String>;

	/** Where the mutator writes the files the compiler read, in the working folder (the build's own, so it is gone when the folder is cleaned). **/
	public static function readsPath(plan:PlanData):String
		return plan.workDir + "/reads.json";

	/** The kept-build folders under `workDir` and the folders of its builds, and the Lime builds kept with them: a clean of the working folder leaves them. **/
	public static function folders(workDir:String):Array<String> {
		var found:Array<String> = [];
		if (!FileSystem.exists(workDir) || !FileSystem.isDirectory(workDir))
			return found;
		own(workDir, found);
		for (f in FileSystem.readDirectory(workDir))
			if (f != DIR && FileSystem.isDirectory(workDir + "/" + f))
				own(workDir + "/" + f, found);
		return found;
	}

	static function own(workDir:String, found:Array<String>):Void {
		var dir = workDir + "/" + DIR;
		if (!FileSystem.exists(dir))
			return;
		found.push(dir);
		// Without its record nothing uses the build again.
		if (FileSystem.exists(dir + "/" + RECORD) && FileSystem.exists(workDir + "/" + Lime.BUILD))
			found.push(workDir + "/" + Lime.BUILD);
	}

	/**
		The build's own working folder is about to be built in: what was kept of an earlier build is not to be taken for this one's.
		A Lime build starts in an empty folder but for the object files of a native one, which the C++ compiler uses again.
	**/
	public static function forget(plan:PlanData, cfg:Settings):Void {
		Files.delete(plan.workDir + "/" + DIR + "/" + RECORD);
		if (cfg.lime != null)
			Files.deleteExcept(plan.workDir + "/" + Lime.BUILD, plan.cppDir == null ? [] : [plan.cppDir]);
	}

	/**
		The kept build, when it can be used again: its files are put back in the working folder and what the build gave is returned.
		Null when there is none or anything it was made from has changed. `now` is the `key` of this run.
	**/
	public static function reuse(plan:PlanData, cfg:Settings, now:Null<String>, pool:Manifest.EntryPool):Null<Built> {
		var dir = plan.workDir + "/" + DIR;
		var record:Dynamic = try Json.parse(File.getContent(dir + "/" + RECORD)) catch (_:Dynamic) return null;
		if (record == null || record.kept != FORMAT)
			return null;
		if (now == null || record.key != now)
			return null;
		for (r in (record.reads : Array<Read>))
			if (!Reads.same(r))
				return null;
		var outputs:Array<Read> = record.outputs;
		if (cfg.lime != null ? outputs.length == 0 : plan.output == null ? outputs.length != 0 : outputs.length != 1 || outputs[0].f != plan.output)
			return null;
		for (o in outputs) {
			var now = Reads.stamp(o.f);
			if (now.s < 0 || now.s != o.s || now.m != o.m)
				return null;
		}
		if (!FileSystem.exists(dir + "/mutants.json") || !FileSystem.exists(dir + "/settings.json"))
			return null;
		try {
			File.copy(dir + "/mutants.json", plan.manifestPath);
			File.copy(dir + "/settings.json", plan.settingsPath);
			var framework = plan.workDir + "/" + UtestHook.FRAMEWORK;
			Files.delete(framework);
			if (FileSystem.exists(dir + "/" + UtestHook.FRAMEWORK))
				File.copy(dir + "/" + UtestHook.FRAMEWORK, framework);
			if (cfg.lime != null) {
				// What the last run's tests wrote beside the program: a new build wouldn't have it.
				var made = [for (o in outputs) o.f => true];
				for (f in Lime.built(plan.workDir))
					if (!made.exists(f))
						Files.delete(f);
			}
		} catch (_:Dynamic) {
			return null;
		}
		var data = Manifest.readData(plan.manifestPath, pool);
		if (data == null)
			return null;
		var reasons = new Map<String, String>();
		for (k in Reflect.fields(record.reasons))
			reasons.set(k, Reflect.field(record.reasons, k));
		return {mutants: data.mutants, reasons: reasons, files: data.files};
	}

	/**
		Keeps the build that was just made. A build that can't be kept, or that wrote no list of what the compiler read, is not.
		`made` is the `key` from before the build, so a change while it was being made builds again.
	**/
	public static function save(plan:PlanData, cfg:Settings, made:Null<String>, built:Built):Void {
		if (made == null)
			return;
		var reads = Reads.read(readsPath(plan));
		if (reads == null)
			return;
		var dir = plan.workDir + "/" + DIR;
		try {
			if (!FileSystem.exists(dir))
				FileSystem.createDirectory(dir);
			File.copy(plan.manifestPath, dir + "/mutants.json");
			File.copy(plan.settingsPath, dir + "/settings.json");
			var framework = plan.workDir + "/" + UtestHook.FRAMEWORK;
			Files.delete(dir + "/" + UtestHook.FRAMEWORK);
			if (FileSystem.exists(framework))
				File.copy(framework, dir + "/" + UtestHook.FRAMEWORK);
			var reasons:Dynamic = {};
			for (k in built.reasons.keys())
				Reflect.setField(reasons, k, built.reasons.get(k));
			var outputs = cfg.lime != null ? [for (f in Lime.built(plan.workDir)) Reads.stamp(f)] : plan.output == null ? [] : [Reads.stamp(plan.output)];
			for (o in outputs)
				if (o.s < 0)
					return;
			File.saveContent(dir + "/" + RECORD, Json.stringify({kept: FORMAT, key: made, reasons: reasons, reads: reads, outputs: outputs}));
		} catch (_:Dynamic) {
			// Not kept: the next run builds.
			Files.delete(dir + "/" + RECORD);
		}
	}

	/**
		What each library of `libs` is now, as `haxelib path` says (its version, its folder, a `haxelib dev` folder, what it depends on),
		for all of them: one process. Null when haxelib can't say, and the build is not kept or used again.
	**/
	public static function libraries(libs:Array<String>, runDir:String, env:Map<String, String>):Null<String> {
		if (libs.length == 0)
			return "";
		var r = try Exec.run("haxelib", ["path"].concat(libs), 120, runDir, Setup.environment(env)) catch (_:Dynamic) null;
		if (r == null || r.timedOut || r.code != 0)
			return null;
		return r.stdout.replace("", "").trim();
	}

	/** What the build is made from that isn't a file the compiler read, as one hash; null when something it is made from can't be had (the build is then made again). **/
	public static function key(plan:PlanData, cfg:Settings):Null<String> {
		if (!plan.keepable)
			return null;
		var libs = cfg.lime != null ? LimeInputs.digest(cfg, plan.runDir, plan.workDir) : libraries(plan.libs, plan.runDir, plan.env);
		if (libs == null)
			return null;
		var env = [for (k in plan.env.keys()) k + "=" + plan.env.get(k)];
		env.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		var parts = [
			"" + FORMAT,
			Version.VERSION,
			haxe(plan),
			Json.stringify([plan.typeCheck.program, plan.typeCheck.args]),
			Json.stringify(env),
			Json.stringify([for (n in ["HAXE_STD_PATH", "HAXEPATH", "HAXELIB_PATH"]) Sys.getEnv(n)]),
			plan.dir,
			plan.runDir,
			Json.stringify(Build.settings(plan, cfg, cfg.mutate, [])),
			plan.output == null ? "" : plan.output,
			libs
		];
		for (f in plan.inputs)
			parts.push(f + " " + (FileSystem.exists(f) && !FileSystem.isDirectory(f) ? Sha1.make(File.getBytes(f)).toHex() : "absent"));
		// hxmutate itself: its macros are compiled into the build but are not among the files of the program.
		var own = [];
		sources(plan.lib, own);
		own.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		for (f in own) {
			var r = Reads.stamp(f);
			parts.push(f + " " + r.s + " " + r.m);
		}
		return Sha1.encode(parts.join("\n"));
	}

	static function sources(folder:String, into:Array<String>):Void {
		if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
			return;
		for (f in FileSystem.readDirectory(folder)) {
			var p = folder + "/" + f;
			if (FileSystem.isDirectory(p))
				sources(p, into);
			else if (f.endsWith(".hx"))
				into.push(p);
		}
	}

	/** What `haxe --version` says; asked once per run. **/
	static function haxe(plan:PlanData):String {
		if (haxeVersion == null) {
			var r = Exec.run("haxe", ["--version"], 60, null, Setup.environment(plan.env));
			haxeVersion = r.code == 0 ? (r.stdout + r.stderr).trim() : "unknown " + Math.random();
		}
		return haxeVersion;
	}
}
