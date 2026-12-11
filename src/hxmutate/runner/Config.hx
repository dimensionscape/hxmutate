package hxmutate.runner;

import haxe.Json;
import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Paths;
import hxmutate.mutators.Mutators;
import sys.FileSystem;
import sys.io.File;

/**
	What `hxmutate.json` says, with defaults filled in. Fields come in groups, one group per
	concern, so that two items adding a field each rarely touch the same lines: to add a field,
	extend its group in `Settings`, in `known`, in `parse` and in the object `parse` returns.
**/
typedef Settings = {
	// What to build and run (A1: dir; A2: run; lane A: lime, in place of hxml)
	hxml:Null<String>,
	lime:Null<LimeSettings>,
	dir:String,
	run:Null<Array<String>>,
	// A command run once in `dir` before the build (`projects.md`); null for none
	prepare:Null<Array<String>>,
	// Environment variables for the build and every test run, on top of hxmutate's own
	env:Map<String, String>,
	// What to mutate
	mutate:Array<String>,
	ignore:Array<IgnoreEntry>,
	// The mutators left out of the run: names from `Mutators.all`
	excludedMutators:Array<String>,
	// The mutators that are off unless asked for (`Mutators.offUnlessAsked`), asked for
	includedMutators:Array<String>,

	// Coverage: what the baseline records ("off", "all" or "perTest")
	coverageAnalysis:String,

	// How long a run may take
	timeoutMS:Float,
	timeoutFactor:Float,
	dryRunTimeoutMinutes:Float,

	// How many mutants are tested at once; null: half the logical processors (`Cpu.defaultWorkers`)
	concurrency:Null<Int>,

	// Which tests take part (F3), and which a mutant runs (F2)
	tests:Array<String>,
	testSelection:String,
	ignoreStatic:Bool,

	// What to do with the result
	breakAt:Null<Float>,
	reportDir:String
}

/** `lime` of `hxmutate.json`: a project built from a Lime project file (`lime.md`). **/
typedef LimeSettings = {
	target:String,
	args:Array<String>,
	/** The project file, relative to `dir`; null lets Lime choose. **/
	project:Null<String>
}

/** One entry of `ignore`: a mutant that is not run, and why (`reading.md`, "Mutants no test can kill"). **/
typedef IgnoreEntry = {
	id:String,
	reason:String
}

/** Reads `hxmutate.json`. Every problem is a Failure naming the file and the field. **/
class Config {
	public static inline var FILE = "hxmutate.json";

	static final known = [
		// build and run
		"hxml",
		"lime",
		"dir",
		"run",
		"prepare",
		"env",
		// mutate
		"mutate",
		"ignore",
		"mutator",
		// coverage
		"coverageAnalysis",
		// timing
		"timeoutMS",
		"timeoutFactor",
		"dryRunTimeoutMinutes",
		// workers
		"concurrency",
		// test selection
		"tests",
		"testSelection",
		"ignoreStatic",
		// result
		"thresholds",
		"reportDir"
	];

	public static function load(dir:String):Settings {
		var path = dir + "/" + FILE;
		if (!FileSystem.exists(path))
			throw new Failure('$FILE: not found in ${Paths.normalize(dir)}');
		var text = try File.getContent(path) catch (e:Dynamic) throw new Failure('$FILE: can\'t be read: $e');
		var settings = parse(text);
		var runDir = Path.isAbsolute(settings.dir) ? settings.dir : dir + "/" + settings.dir;
		if (!FileSystem.exists(runDir) || !FileSystem.isDirectory(runDir))
			throw new Failure('$FILE: field "dir" names ${settings.dir}, which isn\x27t a folder');
		var where = settings.dir == "." ? "" : " in " + settings.dir;
		// A `prepare` command may write the files that are named: they are looked for when the build starts.
		var written = settings.prepare != null;
		if (!written && settings.hxml != null && !FileSystem.exists(runDir + "/" + settings.hxml))
			throw new Failure('$FILE: field "hxml" names ${settings.hxml}, which doesn\x27t exist$where');
		if (!written && settings.lime != null && settings.lime.project != null && !FileSystem.exists(runDir + "/" + settings.lime.project))
			throw new Failure('$FILE: field "lime.project" names ${settings.lime.project}, which doesn\x27t exist$where');
		return settings;
	}

	public static function parse(text:String):Settings {
		var data:Dynamic = try Json.parse(text) catch (e:Dynamic) throw new Failure('$FILE: not valid JSON: $e');
		if (!isObject(data))
			throw new Failure('$FILE: must be a JSON object');
		for (f in Reflect.fields(data))
			if (known.indexOf(f) < 0)
				throw new Failure('$FILE: unknown field "$f"');

		// --- build and run
		var hxml:Dynamic = Reflect.field(data, "hxml");
		var hasLime = Reflect.hasField(data, "lime");
		if (hxml == null && !hasLime)
			throw new Failure('$FILE: one of the fields "hxml" and "lime" is required');
		if (hxml != null && hasLime)
			throw new Failure('$FILE: the fields "hxml" and "lime" can\'t both be set: use one');
		if (hxml != null && (!(hxml is String) || hxml == ""))
			throw new Failure('$FILE: field "hxml" must be the path of an .hxml file');
		var lime = hasLime ? parseLime(Reflect.field(data, "lime")) : null;

		var dir = ".";
		if (Reflect.hasField(data, "dir")) {
			var d:Dynamic = Reflect.field(data, "dir");
			if (!(d is String) || d == "")
				throw new Failure('$FILE: field "dir" must be a folder path');
			dir = Paths.normalize(d);
		}

		var run:Null<Array<String>> = null;
		if (Reflect.hasField(data, "run")) {
			var r:Dynamic = Reflect.field(data, "run");
			if (!(r is Array) || (r : Array<Dynamic>).length == 0)
				throw new Failure('$FILE: field "run" must be a command: a list of strings, the program first');
			for (a in (r : Array<Dynamic>))
				if (!(a is String) || (a == "" && a == (r : Array<Dynamic>)[0]))
					throw new Failure('$FILE: field "run" must be a command: a list of strings, the program first');
			run = r;
		}

		var prepare:Null<Array<String>> = null;
		if (Reflect.hasField(data, "prepare")) {
			var r:Dynamic = Reflect.field(data, "prepare");
			if (!(r is Array) || (r : Array<Dynamic>).length == 0)
				throw new Failure('$FILE: field "prepare" must be a command: a list of strings, the program first');
			for (a in (r : Array<Dynamic>))
				if (!(a is String) || (a == "" && a == (r : Array<Dynamic>)[0]))
					throw new Failure('$FILE: field "prepare" must be a command: a list of strings, the program first');
			prepare = r;
		}

		var env = new Map<String, String>();
		if (Reflect.hasField(data, "env")) {
			var e:Dynamic = Reflect.field(data, "env");
			if (!isObject(e))
				throw new Failure('$FILE: field "env" must be an object of environment variables: names and string values');
			for (k in Reflect.fields(e)) {
				var v:Dynamic = Reflect.field(e, k);
				if (k == "" || k.indexOf("=") >= 0 || !(v is String))
					throw new Failure('$FILE: field "env" must be an object of environment variables: names and string values (see "$k")');
				env.set(k, v);
			}
		}

		// --- mutate
		var mutate:Array<String> = ["src/**/*.hx"];
		if (Reflect.hasField(data, "mutate")) {
			var m:Dynamic = Reflect.field(data, "mutate");
			if (!(m is Array) || (m : Array<Dynamic>).length == 0)
				throw new Failure('$FILE: field "mutate" must be a list of glob patterns');
			for (g in (m : Array<Dynamic>))
				if (!(g is String) || g == "")
					throw new Failure('$FILE: field "mutate" must be a list of glob patterns');
			mutate = m;
		}

		// --- ignore: mutants that are not run; each needs an id and a reason
		var ignore:Array<IgnoreEntry> = [];
		if (Reflect.hasField(data, "ignore")) {
			var list:Dynamic = Reflect.field(data, "ignore");
			if (!(list is Array))
				throw new Failure('$FILE: field "ignore" must be a list of {"id", "reason"} objects');
			for (e in (list : Array<Dynamic>)) {
				if (!isObject(e) || !Reflect.hasField(e, "id") || !Reflect.hasField(e, "reason"))
					throw new Failure('$FILE: field "ignore" must be a list of {"id", "reason"} objects');
				for (f in Reflect.fields(e))
					if (f != "id" && f != "reason")
						throw new Failure('$FILE: unknown field "ignore.$f"');
				var id:Dynamic = Reflect.field(e, "id");
				var reason:Dynamic = Reflect.field(e, "reason");
				if (!(id is String) || id == "")
					throw new Failure('$FILE: field "ignore" needs an "id": the id of a mutant');
				if (!(reason is String) || StringTools.trim(reason) == "")
					throw new Failure('$FILE: field "ignore" needs a "reason" that isn\'t empty (mutant $id)');
				ignore.push({id: id, reason: reason});
			}
		}

		// --- coverage
		var coverageAnalysis = "perTest";
		if (Reflect.hasField(data, "coverageAnalysis")) {
			var c:Dynamic = Reflect.field(data, "coverageAnalysis");
			if (c != "off" && c != "all" && c != "perTest")
				throw new Failure('$FILE: field "coverageAnalysis" must be "off", "all" or "perTest"');
			coverageAnalysis = c;
		}

		// --- timing
		var timeoutMS = number(data, "timeoutMS", 5000, 0, null);
		var timeoutFactor = number(data, "timeoutFactor", 1.5, 0, null);
		if (timeoutFactor == 0)
			throw new Failure('$FILE: field "timeoutFactor" must be more than 0');
		var dryRunTimeoutMinutes = number(data, "dryRunTimeoutMinutes", 5, 0, null);
		if (dryRunTimeoutMinutes == 0)
			throw new Failure('$FILE: field "dryRunTimeoutMinutes" must be more than 0');

		// --- workers
		var concurrency:Null<Int> = null;
		if (Reflect.hasField(data, "concurrency")) {
			var c:Dynamic = Reflect.field(data, "concurrency");
			if (!(c is Int) || (c : Int) < 1)
				throw new Failure('$FILE: field "concurrency" must be a whole number, 1 or more');
			concurrency = c;
		}

		// --- test selection
		var tests:Array<String> = [];
		if (Reflect.hasField(data, "tests")) {
			var ts:Dynamic = Reflect.field(data, "tests");
			if (!(ts is Array) || (ts : Array<Dynamic>).length == 0)
				throw new Failure('$FILE: field "tests" must be a list of test name patterns');
			for (p in (ts : Array<Dynamic>))
				if (!(p is String) || p == "" || p == "!")
					throw new Failure('$FILE: field "tests" must be a list of test name patterns');
			tests = ts;
		}
		var testSelection = "class";
		if (Reflect.hasField(data, "testSelection")) {
			var t:Dynamic = Reflect.field(data, "testSelection");
			if (t != "class" && t != "method")
				throw new Failure('$FILE: field "testSelection" must be "class" or "method"');
			testSelection = t;
		}
		var ignoreStatic = false;
		if (Reflect.hasField(data, "ignoreStatic")) {
			var i:Dynamic = Reflect.field(data, "ignoreStatic");
			if (!(i is Bool))
				throw new Failure('$FILE: field "ignoreStatic" must be true or false');
			ignoreStatic = i;
		}

		var excludedMutators:Array<String> = [];
		var includedMutators:Array<String> = [];
		if (Reflect.hasField(data, "mutator")) {
			var m:Dynamic = Reflect.field(data, "mutator");
			if (!isObject(m))
				throw new Failure('$FILE: field "mutator" must be an object');
			for (f in Reflect.fields(m))
				if (f != "excludedMutations" && f != "includedMutations")
					throw new Failure('$FILE: unknown field "mutator.$f"');
			excludedMutators = mutatorNames(m, "excludedMutations");
			includedMutators = mutatorNames(m, "includedMutations");
			for (n in includedMutators)
				if (excludedMutators.indexOf(n) >= 0)
					throw new Failure('$FILE: "$n" is in both mutator.includedMutations and mutator.excludedMutations');
		}

		// --- result
		var breakAt:Null<Float> = null;
		if (Reflect.hasField(data, "thresholds")) {
			var t:Dynamic = Reflect.field(data, "thresholds");
			if (!isObject(t))
				throw new Failure('$FILE: field "thresholds" must be an object');
			for (f in Reflect.fields(t))
				if (f != "break")
					throw new Failure('$FILE: unknown field "thresholds.$f"');
			if (Reflect.hasField(t, "break") && Reflect.field(t, "break") != null)
				breakAt = number(t, "break", 0, 0, 100, "thresholds.break");
		}

		var reportDir = "reports";
		if (Reflect.hasField(data, "reportDir")) {
			var r:Dynamic = Reflect.field(data, "reportDir");
			if (!(r is String) || r == "")
				throw new Failure('$FILE: field "reportDir" must be a folder path');
			reportDir = Paths.normalize(r);
		}

		return {
			// build and run
			hxml: hxml,
			lime: lime,
			dir: dir,
			run: run,
			prepare: prepare,
			env: env,
			// mutate
			mutate: mutate,
			ignore: ignore,
			excludedMutators: excludedMutators,
			includedMutators: includedMutators,
			// coverage
			coverageAnalysis: coverageAnalysis,
			// timing
			timeoutMS: timeoutMS,
			timeoutFactor: timeoutFactor,
			dryRunTimeoutMinutes: dryRunTimeoutMinutes,
			// workers
			concurrency: concurrency,
			// test selection
			tests: tests,
			testSelection: testSelection,
			ignoreStatic: ignoreStatic,
			// result
			breakAt: breakAt,
			reportDir: reportDir
		};
	}

	/** The Lime targets hxmutate can build and run. **/
	public static final limeTargets = ["neko", "windows", "linux", "mac"];

	static function parseLime(l:Dynamic):LimeSettings {
		if (!isObject(l))
			throw new Failure('$FILE: field "lime" must be an object with a "target"');
		for (f in Reflect.fields(l))
			if (f != "target" && f != "args" && f != "project")
				throw new Failure('$FILE: unknown field "lime.$f"');
		var target:Dynamic = Reflect.field(l, "target");
		if (target == null)
			throw new Failure('$FILE: field "lime.target" is required');
		if (!(target is String) || target == "")
			throw new Failure('$FILE: field "lime.target" must be a Lime target: ${limeTargets.join(", ")}');
		if (limeTargets.indexOf(target) < 0)
			throw new Failure('$FILE: field "lime.target" is "$target", which hxmutate doesn\'t support: it supports ${limeTargets.join(", ")}');
		var args:Array<String> = [];
		if (Reflect.hasField(l, "args")) {
			var a:Dynamic = Reflect.field(l, "args");
			if (!(a is Array))
				throw new Failure('$FILE: field "lime.args" must be a list of strings');
			for (s in (a : Array<Dynamic>))
				if (!(s is String))
					throw new Failure('$FILE: field "lime.args" must be a list of strings');
			args = a;
		}
		var project:Null<String> = null;
		if (Reflect.hasField(l, "project")) {
			var p:Dynamic = Reflect.field(l, "project");
			if (!(p is String) || p == "")
				throw new Failure('$FILE: field "lime.project" must be the path of a project file');
			project = p;
		}
		return {target: target, args: args, project: project};
	}

	/** `mutator.FIELD`: a list of mutator names, each one of `Mutators.all`; none when absent. **/
	static function mutatorNames(m:Dynamic, field:String):Array<String> {
		var names:Array<String> = [];
		if (!Reflect.hasField(m, field))
			return names;
		var x:Dynamic = Reflect.field(m, field);
		if (!(x is Array))
			throw new Failure('$FILE: field "mutator.$field" must be a list of mutator names');
		for (e in (x : Array<Dynamic>)) {
			if (!(e is String) || Mutators.all.indexOf(e) < 0)
				throw new Failure('$FILE: field "mutator.$field" names "$e", which isn\'t a mutator: they are ${Mutators.all.join(", ")}');
			names.push(e);
		}
		return names;
	}

	static function number(data:Dynamic, field:String, def:Float, min:Float, max:Null<Float>, ?name:String):Float {
		if (name == null)
			name = field;
		if (!Reflect.hasField(data, field))
			return def;
		var v:Dynamic = Reflect.field(data, field);
		var range = max == null ? '$min or more' : 'from $min to $max';
		if (!(v is Float) && !(v is Int))
			throw new Failure('$FILE: field "$name" must be a number $range');
		var f:Float = v;
		if (Math.isNaN(f) || f < min || (max != null && f > max))
			throw new Failure('$FILE: field "$name" must be a number $range');
		return f;
	}

	static function isObject(v:Dynamic):Bool {
		return v != null && Reflect.isObject(v) && !(v is String) && !(v is Array);
	}
}
