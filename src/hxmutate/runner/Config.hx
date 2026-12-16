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
	// The page of a `-js` build to open in a browser, relative to `dir` (`targets.md`); null: the build runs on Node
	page:Null<String>,
	// Several test builds in one run (`builds.md`): in place of hxml, lime, dir and run, each build has its own
	builds:Null<Array<BuildSettings>>,
	// The browser program for a build that runs in one (`targets.md`); null: Chrome or Edge, whichever is found
	browser:Null<String>,
	// A command run once in `dir` before the build (`projects.md`); null for none. With `builds`, the default of a build with none of its own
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

	// Keep every result and reuse those of an earlier run that still hold (`incremental.md`)
	incremental:Bool,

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

/** One test build of `builds` (`builds.md`): what `hxml`, `lime`, `dir` and `run` are for a project of one build. **/
typedef BuildSettings = {
	name:String,
	dir:String,
	hxml:Null<String>,
	lime:Null<LimeSettings>,
	run:Null<Array<String>>,
	/** The page of a `-js` build to open in a browser, relative to `dir`; null: Node. **/
	page:Null<String>,
	/** Run once in this build's `dir` before it is built; null: the top-level `prepare`, if any. **/
	prepare:Null<Array<String>>
}

/** One entry of `ignore`: a mutant that is not run, and why (`reading.md`, "Mutants no test can kill"). **/
typedef IgnoreEntry = {
	id:String,
	reason:String
}

/** Reads `hxmutate.json`. Every problem is a Failure naming the file and the field. **/
class Config {
	public static inline var DEFAULT = "hxmutate.json";

	/** The configuration file of this run, as named: `hxmutate.json`, or what `--config` says. Messages name it. **/
	public static var FILE = DEFAULT;

	/** The working folder of the run, in the project folder: `.hxmutate`, or with `--config FILE` one of its own, so each config file keeps its own saved results. **/
	public static function workFolder(dir:String):String {
		if (FILE == DEFAULT)
			return ".hxmutate";
		var stem = ~/[^A-Za-z0-9_.-]+/g.replace(Path.withoutExtension(Path.withoutDirectory(FILE)), "_");
		var where = Paths.normalize(Path.isAbsolute(FILE) ? FILE : Path.normalize(dir + "/" + FILE));
		return ".hxmutate-" + stem + "-" + haxe.crypto.Sha1.encode(where).substr(0, 6);
	}

	/** The path of the configuration file for the project in `dir`. **/
	public static function path(dir:String):String
		return Path.isAbsolute(FILE) ? FILE : dir + "/" + FILE;

	static final known = [
		// build and run
		"hxml",
		"lime",
		"dir",
		"run",
		"page",
		"builds",
		"prepare",
		"env",
		"browser",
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
		// incremental
		"incremental",
		// result
		"thresholds",
		"reportDir"
	];

	/** Reads `file` (null: `hxmutate.json`) of the project in `dir`; it is also the file the messages name until the run ends. **/
	public static function load(dir:String, ?file:String):Settings {
		FILE = file == null ? DEFAULT : file;
		var path = path(dir);
		if (!FileSystem.exists(path))
			throw new Failure('$FILE: not found in ${Paths.normalize(dir)}');
		var text = try File.getContent(path) catch (e:Dynamic) throw new Failure('$FILE: can\'t be read: $e');
		var settings = parse(text);
		if (settings.builds != null) {
			for (i in 0...settings.builds.length)
				checkBuild(dir, settings.builds[i], i, settings.prepare != null);
			return settings;
		}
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

	/** The folder, hxml and Lime project of build `i` of `builds` exist. **/
	static function checkBuild(dir:String, b:BuildSettings, i:Int, sharedPrepare:Bool):Void {
		var runDir = Path.isAbsolute(b.dir) ? b.dir : dir + "/" + b.dir;
		if (!FileSystem.exists(runDir) || !FileSystem.isDirectory(runDir))
			throw new Failure('$FILE: field "builds[$i].dir" (build ${b.name}) names ${b.dir}, which isn\x27t a folder');
		var where = b.dir == "." ? "" : " in " + b.dir;
		var written = b.prepare != null || sharedPrepare;
		if (!written && b.hxml != null && !FileSystem.exists(runDir + "/" + b.hxml))
			throw new Failure('$FILE: field "builds[$i].hxml" (build ${b.name}) names ${b.hxml}, which doesn\x27t exist$where');
		if (!written && b.lime != null && b.lime.project != null && !FileSystem.exists(runDir + "/" + b.lime.project))
			throw new Failure('$FILE: field "builds[$i].lime.project" (build ${b.name}) names ${b.lime.project}, which doesn\x27t exist$where');
	}

	public static function parse(text:String):Settings {
		var data:Dynamic = try Json.parse(text) catch (e:Dynamic) throw new Failure('$FILE: not valid JSON: $e');
		if (!isObject(data))
			throw new Failure('$FILE: must be a JSON object');
		for (f in Reflect.fields(data))
			if (known.indexOf(f) < 0)
				throw new Failure('$FILE: unknown field "$f"' + (f == "exclude" ? '. To leave files out, start a pattern in mutate with !, such as "!src/ui/Scroller.hx"' : ""));

		// --- build and run
		var hxml:Dynamic = Reflect.field(data, "hxml");
		var hasLime = Reflect.hasField(data, "lime");
		var builds:Null<Array<BuildSettings>> = null;
		if (Reflect.hasField(data, "builds")) {
			for (f in ["hxml", "lime", "dir", "run", "page"])
				if (Reflect.hasField(data, f))
					throw new Failure('$FILE: field "builds" takes the place of "hxml", "lime", "dir", "run" and "page": "$f" goes in each build');
			builds = parseBuilds(Reflect.field(data, "builds"));
			hxml = null;
			hasLime = false;
		}
		if (hxml == null && !hasLime && builds == null)
			throw new Failure('$FILE: one of the fields "hxml", "lime" and "builds" is required');
		if (hxml != null && hasLime)
			throw new Failure('$FILE: the fields "hxml" and "lime" can\'t both be set: use one');
		if (hxml != null && (!(hxml is String) || hxml == ""))
			throw new Failure('$FILE: field "hxml" must be the path of an .hxml file');
		var lime = hasLime ? parseLime(Reflect.field(data, "lime")) : null;

		var dir = ".";
		if (builds == null && Reflect.hasField(data, "dir")) {
			var d:Dynamic = Reflect.field(data, "dir");
			if (!(d is String) || d == "")
				throw new Failure('$FILE: field "dir" must be a folder path');
			dir = Paths.normalize(d);
		}

		var run:Null<Array<String>> = null;
		if (builds == null && Reflect.hasField(data, "run"))
			run = parseRun(Reflect.field(data, "run"), '"run"');
		var page = builds == null ? parsePage(data, "page", lime != null, run != null) : null;
		var prepare:Null<Array<String>> = Reflect.hasField(data, "prepare") ? parseRun(Reflect.field(data, "prepare"), '"prepare"') : null;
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

		var browser:Null<String> = null;
		if (Reflect.hasField(data, "browser")) {
			var b:Dynamic = Reflect.field(data, "browser");
			if (!(b is String) || StringTools.trim(b) == "")
				throw new Failure('$FILE: field "browser" must be the name or path of a browser program');
			browser = b;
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
		checkTests(tests, builds);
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

		// --- incremental
		var incremental = false;
		if (Reflect.hasField(data, "incremental")) {
			var i:Dynamic = Reflect.field(data, "incremental");
			if (!(i is Bool))
				throw new Failure('$FILE: field "incremental" must be true or false');
			incremental = i;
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
			page: page,
			builds: builds,
			browser: browser,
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
			// incremental
			incremental: incremental,
			// result
			breakAt: breakAt,
			reportDir: reportDir
		};
	}

	/**
		`page`: the page a `-js` build is opened at in a browser, relative to the build's `dir`. Null when absent.
		It is for an hxml: a Lime project has its own page, and `run` says what runs, so neither goes with it.
		That the hxml has a `-js` line, and the page's folder holds its file, is checked when the plan is made.
	**/
	static function parsePage(data:Dynamic, at:String, hasLime:Bool, hasRun:Bool):Null<String> {
		var field = at.indexOf(".") >= 0 ? at.substr(at.lastIndexOf(".") + 1) : at;
		if (!Reflect.hasField(data, field))
			return null;
		var p:Dynamic = Reflect.field(data, field);
		if (!(p is String) || StringTools.trim(p) == "" || Path.isAbsolute(p) || ~/(^|[\/\\])\.\.([\/\\]|$)/.match(p))
			throw new Failure('$FILE: field "$at" must be the path of an HTML page inside the build\'s folder, such as "bin/index.html"');
		if (hasLime)
			throw new Failure('$FILE: field "$at" goes with "hxml": a Lime project with target html5 opens its own page');
		if (hasRun)
			throw new Failure('$FILE: the fields "$at" and "${at.substr(0, at.length - 4)}run" can\'t both be set: "page" opens the build\'s page in a browser, and "run" starts your own command');
		return Paths.normalize(p);
	}

	static function parseRun(r:Dynamic, field:String):Array<String> {
		var message = '$FILE: field $field must be a command: a list of strings, the program first';
		if (!(r is Array) || (r : Array<Dynamic>).length == 0)
			throw new Failure(message);
		for (a in (r : Array<Dynamic>))
			if (!(a is String) || (a == "" && a == (r : Array<Dynamic>)[0]))
				throw new Failure(message);
		return r;
	}

	/** `builds`: a list of builds, each with a unique `name`, and a `dir`, `hxml` or `lime`, and `run`. **/
	static function parseBuilds(list:Dynamic):Array<BuildSettings> {
		if (!(list is Array) || (list : Array<Dynamic>).length == 0)
			throw new Failure('$FILE: field "builds" must be a list of builds: objects with a "name" and an "hxml" or a "lime"');
		var builds:Array<BuildSettings> = [];
		var i = 0;
		for (b in (list : Array<Dynamic>)) {
			var at = 'builds[$i]';
			if (!isObject(b))
				throw new Failure('$FILE: field "$at" must be an object with a "name" and an "hxml" or a "lime"');
			for (f in Reflect.fields(b))
				if (["name", "dir", "hxml", "lime", "run", "page", "prepare"].indexOf(f) < 0)
					throw new Failure('$FILE: unknown field "$at.$f"');
			var name:Dynamic = Reflect.field(b, "name");
			if (name == null)
				throw new Failure('$FILE: field "$at.name" is required');
			if (!(name is String) || !~/^[A-Za-z0-9_][A-Za-z0-9_.-]*$/.match(name))
				throw new Failure('$FILE: field "$at.name" must be a name of letters, digits, "_", "-" and ".", such as "unit"');
			for (o in builds)
				if (o.name == name)
					throw new Failure('$FILE: two builds are named "$name"');
			var hxml:Dynamic = Reflect.field(b, "hxml");
			var hasLime = Reflect.hasField(b, "lime");
			if (hxml == null && !hasLime)
				throw new Failure('$FILE: build "$name" needs one of the fields "hxml" and "lime"');
			if (hxml != null && hasLime)
				throw new Failure('$FILE: build "$name": the fields "hxml" and "lime" can\'t both be set: use one');
			if (hxml != null && (!(hxml is String) || hxml == ""))
				throw new Failure('$FILE: field "$at.hxml" must be the path of an .hxml file');
			var dir = ".";
			if (Reflect.hasField(b, "dir")) {
				var d:Dynamic = Reflect.field(b, "dir");
				if (!(d is String) || d == "")
					throw new Failure('$FILE: field "$at.dir" must be a folder path');
				dir = Paths.normalize(d);
			}
			var run = Reflect.hasField(b, "run") ? parseRun(Reflect.field(b, "run"), '"$at.run"') : null;
			builds.push({
				name: name,
				dir: dir,
				hxml: hxml,
				lime: hasLime ? parseLime(Reflect.field(b, "lime"), '$at.lime') : null,
				run: run,
				page: parsePage(b, '$at.page', hasLime, run != null),
				prepare: Reflect.hasField(b, "prepare") ? parseRun(Reflect.field(b, "prepare"), '"$at.prepare"') : null
			});
			i++;
		}
		return builds;
	}

	// --- the builds of a run, and the tests of each

	/**
		The builds of a run, each as the settings of a project of that one build: `dir`, `hxml`, `lime`, `run`
		and `prepare` its own (the top-level `prepare` when it has none), `tests` the patterns that apply to it, the rest shared. A project with no `builds` is one
		build with no name. With more than one build each has its name; one build in `builds` is a plain one.
	**/
	public static function expand(cfg:Settings):Array<{name:Null<String>, cfg:Settings}> {
		if (cfg.builds == null)
			return [{name: null, cfg: cfg}];
		var several = cfg.builds.length > 1;
		var out = [];
		for (b in cfg.builds) {
			var c:Settings = Reflect.copy(cfg);
			c.builds = null;
			c.dir = b.dir;
			c.hxml = b.hxml;
			c.lime = b.lime;
			c.run = b.run;
			c.page = b.page;
			c.prepare = b.prepare != null ? b.prepare : cfg.prepare;
			c.tests = several ? testsFor(cfg.tests, b.name) : cfg.tests;
			out.push({name: several ? b.name : null, cfg: c});
		}
		return out;
	}

	/** A `tests` pattern split into its parts: `!`, the build it names (if any) and the pattern for the tests. **/
	public static function splitPattern(p:String):{not:Bool, build:Null<String>, rest:String} {
		var not = p.charAt(0) == "!";
		var body = not ? p.substr(1) : p;
		var colon = body.indexOf(":");
		return colon < 0 ? {not: not, build: null, rest: body} : {not: not, build: body.substr(0, colon), rest: body.substr(colon + 1)};
	}

	/** The patterns of `tests` that apply to the build `name`, as the tests' own names: those with no build and those that name it. **/
	public static function testsFor(tests:Array<String>, name:String):Array<String> {
		var out = [];
		for (p in tests) {
			var s = splitPattern(p);
			if (s.build == null)
				out.push(p);
			else if (s.build == name)
				out.push((s.not ? "!" : "") + s.rest);
		}
		return out;
	}

	/** A pattern that names a build must name one of `builds`, and say which tests of it. Used for `tests` and `--tests`. **/
	public static function checkTests(tests:Array<String>, builds:Null<Array<BuildSettings>>):Void {
		if (builds == null || builds.length < 2)
			return;
		for (p in tests) {
			var s = splitPattern(p);
			if (s.build == null)
				continue;
			if (!Lambda.exists(builds, b -> b.name == s.build))
				throw new Failure('$FILE: field "tests" names the build "${s.build}" in "$p", which isn\'t in builds: they are ${[for (b in builds) b.name].join(", ")}');
			if (s.rest == "")
				throw new Failure('$FILE: field "tests" has "$p": after the build\'s name and a colon it needs a test pattern, such as ${s.build}:*');
		}
	}

	/** The Lime targets hxmutate can build and run. **/
	public static final limeTargets = ["neko", "windows", "linux", "mac", "html5"];

	static function parseLime(l:Dynamic, at = "lime"):LimeSettings {
		if (!isObject(l))
			throw new Failure('$FILE: field "$at" must be an object with a "target"');
		for (f in Reflect.fields(l))
			if (f != "target" && f != "args" && f != "project")
				throw new Failure('$FILE: unknown field "$at.$f"');
		var target:Dynamic = Reflect.field(l, "target");
		if (target == null)
			throw new Failure('$FILE: field "$at.target" is required');
		if (!(target is String) || target == "")
			throw new Failure('$FILE: field "$at.target" must be a Lime target: ${limeTargets.join(", ")}');
		if (limeTargets.indexOf(target) < 0)
			throw new Failure('$FILE: field "$at.target" is "$target", which hxmutate doesn\'t support: it supports ${limeTargets.join(", ")}');
		var args:Array<String> = [];
		if (Reflect.hasField(l, "args")) {
			var a:Dynamic = Reflect.field(l, "args");
			if (!(a is Array))
				throw new Failure('$FILE: field "$at.args" must be a list of strings');
			for (s in (a : Array<Dynamic>))
				if (!(s is String))
					throw new Failure('$FILE: field "$at.args" must be a list of strings');
			args = a;
		}
		var project:Null<String> = null;
		if (Reflect.hasField(l, "project")) {
			var p:Dynamic = Reflect.field(l, "project");
			if (!(p is String) || p == "")
				throw new Failure('$FILE: field "$at.project" must be the path of a project file');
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
