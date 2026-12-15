package hxmutate.runner;

import haxe.Json;
import haxe.crypto.Sha1;
import hxmutate.Version;
import hxmutate.runner.Builds.Session;
import hxmutate.runner.Report.MutantResult;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	Incremental runs (`incremental.md`). With `--incremental` (or `"incremental": true`) a finished run keeps the result of every
	mutant in `.hxmutate/incremental.json`, and the next run takes a mutant's result from it when nothing the result rests on has changed.
	A result rests on a key made of:

	- the mutant's id;
	- the source text of the function it is in (its lines in the file, or the whole file when the manifest has no function);
	- the tests that reach it, and the source file of each of those test classes: with `perTest` the names the baseline saw reach it, and
	  their classes' files; with no test reaching it, "none" (a `NoCoverage` result rests on that and on the first two); without
	  per-test coverage every test counts, and the tests are the compiled files that no mutant is in;
	- `hxmutate.json` apart from `concurrency`, `reportDir` and `incremental`, hxmutate's version, and the `tests` patterns of the run.

	The file holds a result for each mutant (`build` and a tab before the id, with several builds). `Saved` is another file, for a stopped run.
**/
class Incremental {
	public static inline var FILE = "incremental.json";
	static inline var FORMAT = 1;

	/** What every key shares: hxmutate's version and `hxmutate.json` less what a result doesn't rest on. **/
	public static function context(dir:String):String {
		var text = try File.getContent(Config.path(dir)) catch (_:Dynamic) "";
		var data:Dynamic = try Json.parse(text) catch (_:Dynamic) null;
		if (data != null && Reflect.isObject(data) && !(data is Array)) {
			for (f in ["concurrency", "reportDir", "incremental"])
				Reflect.deleteField(data, f);
			text = Json.stringify(data);
		}
		return Sha1.encode(Version.VERSION + "\n" + text);
	}

	/** The key of every mutant of the session, by id. **/
	public static function keys(dir:String, context:String, s:Session, ignores:Map<String, String>):Map<String, String> {
		var files = s.compiled != null && s.compiled.files != null ? s.compiled.files : [];
		var hasMutants = new Map<String, Bool>();
		for (m in s.built.mutants)
			hasMutants.set(m.file, true);
		// With no way to tell which files are the tests, the files no mutant is in are.
		var other = Sha1.encode([for (f in files) if (!hasMutants.exists(f.file)) f.file + " " + f.hash].join("\n"));
		var byClass = new Map<String, String>();
		function classFiles(cls:String):String {
			var h = byClass.get(cls);
			if (h == null) {
				var rel = cls.split(".").join("/") + ".hx";
				var found = [for (f in files) if (f.file == rel || f.file.endsWith("/" + rel)) f.hash];
				byClass.set(cls, h = found.length == 0 ? "other " + other : found.join(" "));
			}
			return h;
		}
		var selected = s.selected;
		var allTests = other;
		if (selected != null) {
			var classes:Array<String> = [];
			for (t in selected.observed.tests)
				if (classes.indexOf(Selection.classOf(t.name)) < 0)
					classes.push(Selection.classOf(t.name));
			classes.sort(compare);
			allTests = Sha1.encode([for (c in classes) c + " " + classFiles(c)].join("\n"));
		}
		var texts = new Map<String, Array<String>>();
		function functionText(m:hxmutate.Manifest.ManifestEntry):String {
			var lines = texts.get(m.file);
			if (lines == null)
				texts.set(m.file, lines = (try File.getContent(dir + "/" + m.file) catch (_:Dynamic) "").replace("\r", "").split("\n"));
			return m.fn == null ? lines.join("\n") : lines.slice(m.fn.first - 1, m.fn.last).join("\n");
		}
		var base = context + "\n" + s.cfg.tests.join("\n");
		var out = new Map<String, String>();
		for (m in s.built.mutants) {
			var tests:String;
			if (m.excluded) {
				tests = "excluded";
			} else if (ignores != null && ignores.exists(m.id)) {
				tests = "ignored";
			} else if (selected != null) {
				var c = selected.choices.get(m.id);
				if (c == null) {
					tests = "none";
				} else if (c.ignored) {
					tests = "ignored";
				} else if (c.all) {
					tests = "all " + allTests;
				} else {
					var classes:Array<String> = [];
					for (n in c.reachedBy)
						if (classes.indexOf(Selection.classOf(n)) < 0)
							classes.push(Selection.classOf(n));
					// What the run executes besides: the classes these depend on.
					var todo = classes.copy();
					while (todo.length > 0) {
						var deps = selected.observed.depends.get(todo.pop());
						if (deps != null)
							for (d in deps)
								if (classes.indexOf(d) < 0) {
									classes.push(d);
									todo.push(d);
								}
					}
					classes.sort(compare);
					tests = "tests " + c.reachedBy.join(",") + "\n" + [for (cls in classes) cls + " " + classFiles(cls)].join("\n");
				}
			} else if (s.reached != null && !s.reached.exists(m.id)) {
				tests = "none";
			} else {
				tests = "all " + allTests;
			}
			out.set(m.id, Sha1.encode([base, m.id, Sha1.encode(functionText(m)), Sha1.encode(tests)].join("\n")));
		}
		return out;
	}

	static function compare(a:String, b:String):Int
		return a < b ? -1 : a > b ? 1 : 0;

	/** The name a result is kept under: the id, and with several builds the build's name and a tab first. **/
	public static function scope(build:Null<String>, id:String):String
		return build == null ? id : build + "\t" + id;

	/** The saved results, by scope; none when there is no file or it can't be read. **/
	public static function read(root:String):Map<String, Dynamic> {
		var found = new Map<String, Dynamic>();
		var path = root + "/" + FILE;
		if (!FileSystem.exists(path))
			return found;
		try {
			var data:Dynamic = Json.parse(File.getContent(path));
			if (data.incremental != FORMAT)
				return found;
			for (k in Reflect.fields(data.results)) {
				var e:Dynamic = Reflect.field(data.results, k);
				if (e != null && e.key != null && e.status != null)
					found.set(k, e);
			}
		} catch (_:Dynamic) {
			return new Map();
		}
		return found;
	}

	/** The saved results of the session whose key is the one it has now, by id. **/
	public static function reusable(stored:Map<String, Dynamic>, s:Session, keys:Map<String, String>):Map<String, Dynamic> {
		var found = new Map<String, Dynamic>();
		for (m in s.built.mutants) {
			var e = stored.get(scope(s.name, m.id));
			if (e != null && e.key == keys.get(m.id))
				found.set(m.id, e);
		}
		return found;
	}

	/** What is kept of a result: its key and what the report needs. **/
	public static function entry(r:MutantResult, key:String):Dynamic {
		var o:Dynamic = {key: key, status: r.status};
		if (r.statusReason != null)
			o.statusReason = r.statusReason;
		if (r.duration != null)
			o.duration = r.duration;
		if (r.killedBy != null)
			o.killedBy = r.killedBy;
		return o;
	}

	/** Puts the saved result of the mutant into `r`. **/
	public static function apply(r:MutantResult, o:Dynamic):Void {
		r.status = o.status;
		if (o.statusReason != null)
			r.statusReason = o.statusReason;
		if (o.duration != null)
			r.duration = o.duration;
		if (o.killedBy != null)
			r.killedBy = o.killedBy;
	}

	/**
		Takes the working folder away with `remove`, as a finished run does, and leaves the saved results in it: `entries` when the run
		made some, else the file that was there (a run that didn't ask for them leaves them alone).
	**/
	public static function finish(root:String, entries:Null<Map<String, Dynamic>>, remove:() -> Void):Void {
		var path = root + "/" + FILE;
		var text:Null<String> = null;
		if (entries == null) {
			if (FileSystem.exists(path))
				text = File.getContent(path);
		} else {
			var names = [for (k in entries.keys()) k];
			names.sort(compare);
			var results:Dynamic = {};
			for (k in names)
				Reflect.setField(results, k, entries.get(k));
			text = Json.stringify({incremental: FORMAT, version: Version.VERSION, results: results});
		}
		remove();
		if (text != null) {
			if (!FileSystem.exists(root))
				FileSystem.createDirectory(root);
			File.saveContent(path, text);
		}
	}
}
