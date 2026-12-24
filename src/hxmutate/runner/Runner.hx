package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Glob;
import hxmutate.Manifest;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.Paths;
import hxmutate.UtestHook;
import hxmutate.rt.Env;
import hxmutate.runner.Builds.Session;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Mutants.Estimate;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	One run of hxmutate over a project: configuration, plan, build, baseline, each mutant, report.
	This module only puts the steps in order; each is a module of its own in this folder.
**/
class Runner {
	/**
		Runs hxmutate in `projectDir`, with hxmutate's own sources in `libDir/src`.
		Returns the exit status: 0 done, 1 below `thresholds.break`, 2 couldn't run.
		`options` are the command line's (see `Cli`): `--mutate` replaces the configuration's `mutate`,
		`--list` prints the mutants and returns 0 without a test run, and an error in them is exit 2.
	**/
	public static function run(projectDir:String, libDir:String, ?print:String->Void, ?printError:String->Void, ?options:Options):Int {
		// The configuration file named by `--config` is the one messages name until the run ends.
		try {
			var status = runOne(projectDir, libDir, print, printError, options);
			Config.FILE = Config.DEFAULT;
			return status;
		} catch (e:Dynamic) {
			Config.FILE = Config.DEFAULT;
			throw e;
		}
	}

	static function runOne(projectDir:String, libDir:String, ?print:String->Void, ?printError:String->Void, ?options:Options):Int {
		if (print == null)
			print = s -> {
				Sys.println(s);
				Sys.stdout().flush();
			};
		if (printError == null)
			printError = s -> Sys.stderr().writeString(s + "\n");
		if (options != null && options.error != null) {
			printError("hxmutate: error: " + options.error);
			return 2;
		}
		var cwd = Sys.getCwd();
		try {
			var status = runIn(projectDir, libDir, print, printError, options);
			BrowserRun.sweep();
			Watchdog.stop();
			Sys.setCwd(cwd);
			return status;
		} catch (f:Failure) {
			BrowserRun.sweep();
			Watchdog.stop();
			Sys.setCwd(cwd);
			leaveNothing(projectDir);
			Sys.putEnv(Env.ACTIVE, "");
			Sys.putEnv(Env.COVERAGE, "");
			Sys.putEnv(Env.TESTS, "");
			Sys.putEnv(Env.RESULTS, "");
			Sys.putEnv(Env.WORKER, "");
			printError("hxmutate: error: " + f.message);
			return 2;
		} catch (e:Dynamic) {
			// Not one of ours: still give back the folder and environment the caller had.
			BrowserRun.sweep();
			Watchdog.stop();
			Sys.setCwd(cwd);
			Sys.putEnv(Env.ACTIVE, "");
			Sys.putEnv(Env.WORKER, "");
			throw e;
		}
	}

	static function runIn(projectDir:String, libDir:String, print:String->Void, printError:String->Void, options:Null<Options>):Int {
		if (!FileSystem.exists(projectDir) || !FileSystem.isDirectory(projectDir))
			throw new Failure('no folder at $projectDir');
		var dir = Paths.normalize(FileSystem.fullPath(projectDir));
		var cfg = Config.load(dir, options == null ? null : options.config);
		if (options != null && options.mutate != null)
			cfg.mutate = options.mutate;
		for (p in Manifest.unmatched(dir, cfg.mutate))
			print(Manifest.unmatchedWarning(p));
		if (options != null && options.tests != null) {
			cfg.tests = options.tests;
			Config.checkTests(cfg.tests, cfg.builds);
		}
		if (options != null && options.concurrency != null)
			cfg.concurrency = options.concurrency;
		var workers = cfg.concurrency != null ? cfg.concurrency : Cpu.defaultWorkers();

		// Each build of `builds` is a session of its own: one build of its own folder, tests and baseline, in the order the file gives (`builds.md`).
		var all:Array<Session> = [];
		for (b in Config.expand(cfg)) {
			var name = b.name, bcfg = b.cfg;
			// Once, in the build's `dir`, before it is built: it may write the files the build reads (`projects.md`).
			inBuild(name, () -> Setup.prepare(Paths.normalize(Path.isAbsolute(bcfg.dir) ? bcfg.dir : Path.normalize(dir + "/" + bcfg.dir)), bcfg.prepare, Setup.environment(bcfg.env)));
			var plan = inBuild(name, () -> Plan.make(dir, bcfg, libDir, name));
			all.push({name: name, cfg: bcfg, plan: plan, built: null, compiled: null});
		}
		var several = all.length > 1;
		var root = all[0].plan.workRoot;
		try {
			for (s in all) {
				Sys.setCwd(s.plan.runDir);
				mkdirs(s.plan.workRoot);
				mkdirs(s.plan.workDir);
				if (s.plan.buildHxml != null)
					File.saveContent(s.plan.buildHxml.path, s.plan.buildHxml.text);
			}
		} catch (e:Dynamic) {
			throw new Failure('can\'t create ${all[0].plan.reportDir}: $e');
		}

		Sys.putEnv(Env.ACTIVE, "");
		// A test program that is left running is stopped with the run: the compiled one is in the build folder.
		var sweep:Array<String> = [];
		for (s in all) {
			sweep.push(s.plan.workDir);
			if (s.plan.cppDir != null)
				sweep.push(s.plan.cppDir);
		}
		Watchdog.start(sweep);
		var pool = new Manifest.EntryPool();
		for (s in all) {
			Sys.setCwd(s.plan.runDir);
			var list = options != null && options.list; // a list is only the mutants
			var made = inBuild(s.name, () -> Kept.key(s.plan, s.cfg));
			var kept = options != null && options.fresh ? null : inBuild(s.name, () -> Kept.reuse(s.plan, s.cfg, made, pool));
			if (kept != null) {
				s.built = kept;
				if (!list)
					print((s.name == null ? "hxmutate: " : 'hxmutate: ${s.name}: ') + "using the last build: nothing it was made from has changed");
			} else {
				if (!list)
					print(s.name == null ? 'hxmutate: building the tests' : 'hxmutate: building ${s.name}');
				inBuild(s.name, () -> Kept.forget(s.plan, s.cfg));
				s.built = inBuild(s.name, () -> Build.run(s.plan, s.cfg, pool));
				Kept.save(s.plan, s.cfg, made, s.built);
			}
			s.compiled = {mutants: s.built.mutants, files: s.built.files};
			Program.made(s.plan);
		}
		var compiledFiles = Builds.files(all);
		var hasFiles = Lambda.exists(all, s -> s.compiled != null && s.compiled.files != null);
		// A build that compiles none of the mutants has nothing to test.
		var sessions = all;
		if (several) {
			sessions = [for (s in all) if (s.built.mutants.length > 0) s];
			for (s in all)
				if (s.built.mutants.length == 0)
					print('hxmutate: ${s.name}: no mutant is in this build');
		}
		var built = sessions.length == 0 ? {mutants: [], reasons: new Map()} : Builds.union(sessions);
		if (built.mutants.length == 0)
			throw new Failure(nothingToMutate(dir, cfg, several));
		// A run in parts (`incremental.md`): this part's mutants only; the build and the baseline are whole.
		var part = options == null ? null : options.shard;
		var partLine:Null<String> = null;
		if (part != null) {
			var mine = Shard.ids(built.mutants, part);
			partLine = 'hxmutate: part ${part.k} of ${part.n}: ${Lambda.count({iterator: () -> mine.keys()})} of ${built.mutants.length} mutants';
			built = Builds.only(built, mine);
			for (s in sessions)
				s.built = Builds.only(s.built, mine);
		}
		for (s in sessions) {
			var plan = s.plan;
			if (plan.program != null && plan.test.length == 1 && plan.test[0].program == plan.program && !FileSystem.exists(plan.program))
				throw new Failure((s.name == null ? "" : 'build ${s.name}: ') + 'the build made no program at ${plan.program}: hxmutate runs it when nothing else says what to run');
			var page = Plan.page(plan);
			if (page != null && !FileSystem.exists(page.folder + "/" + page.file))
				throw new Failure((s.name == null ? "" : 'build ${s.name}: ') + 'the build made no page at ${page.folder}/${page.file}: a browser opens it to run the tests');
		}
		if (options != null && options.list) {
			for (line in listLines(dir, built.mutants))
				print(line);
			Saved.clean(root);
			return 0;
		}
		if (partLine != null)
			print(partLine);
		var ignores = Ignore.reasons(cfg);
		var unnamed = Ignore.unnamed(cfg, built);
		var only = options == null || options.only == null ? null : Only.select(built, options.only);
		var onlyIds:Null<Map<String, Bool>> = only == null ? null : [for (m in only.mutants) m.id => true];
		if (hasFiles) {
			for (line in Manifest.outsideLines(Manifest.filesNotInBuild(dir, cfg.mutate, compiledFiles), several ? "any test build" : "the test build"))
				print(line);
		}
		// With several builds a line says which build it is of: `hxmutate: NAME: ...` for hxmutate's own lines, else `NAME: [1/5] ...`.
		function said(s:Session):String->Void
			return s.name == null ? print : line -> print(line.startsWith("hxmutate: ") ? "hxmutate: " + s.name + ": " + line.substr(10) : s.name + ": " + line);

		// A Lime build opens a window for each test run: said once, before the first of them.
		for (s in sessions) {
			var tip = Lime.windowTip(s.cfg);
			if (tip != null) {
				print(tip);
				break;
			}
		}
		// The baseline of each build: its tests run with no mutant, which also says what they reach.
		for (s in sessions) {
			var plan = s.plan;
			Sys.setCwd(plan.runDir);
			s.coverage = s.cfg.coverageAnalysis == "off" ? null : plan.workDir + "/coverage.txt";
			if (s.cfg.tests.length > 0 && !FileSystem.exists(plan.workDir + "/" + UtestHook.FRAMEWORK))
				throw new Failure((s.name == null ? "" : 'build ${s.name}: ') + 'tests (or --tests) needs a test framework hxmutate knows, and the build has none');
			// A page has no exit status, so a browser build is judged by what the test framework's adapter sends back.
			if (Plan.page(plan) != null && !FileSystem.exists(plan.workDir + "/" + UtestHook.FRAMEWORK))
				throw new Failure((s.name == null ? "" : 'build ${s.name}: ') + 'a build that runs in a browser needs a test framework hxmutate knows, and the build has none: a page has no exit status, so the adapter of the test framework tells hxmutate how each test went');
			Selection.beforeBaseline(plan, s.cfg.tests);
			print(s.name == null ? 'hxmutate: running the tests without mutants' : 'hxmutate: ${s.name}: running the tests without mutants');
			s.baselineSeconds = inBuild(s.name, () -> Baseline.run(plan, s.cfg.dryRunTimeoutMinutes, s.coverage));
			Program.afterBaseline(plan);
			var noTest = Baseline.warnIfNoTest(plan, said(s));
			var depends = Selection.afterBaseline(plan);
			s.reached = s.coverage == null ? null : inBuild(s.name, () -> reachedBy(s.coverage, s.built.mutants, noTest));
			s.selected = s.coverage == null || noTest ? null : Selection.prepare(plan, s.cfg, s.built, CoverageFile.read(s.coverage), s.baselineSeconds, depends, said(s));
			plan.eachTest = Selection.eachTest(plan, s.cfg);
			plan.quickest = s.selected == null ? null : Program.quickest(s.selected.observed);
		}
		// With several workers: the tests run all at once first, and that sets the timeouts (`Load`).
		for (s in sessions) {
			Sys.setCwd(s.plan.runDir);
			Selection.useTests(s.cfg.tests);
			var mine = onlyIds == null ? s.built : Builds.only(s.built, onlyIds);
			s.load = inBuild(s.name, () -> Load.round(s.plan, s.cfg, Mutants.runs(mine, s.reached, s.selected, ignores), workers, s.baselineSeconds, s.selected != null, said(s)));
		}
		var killed = new Map<String, Bool>();
		if (only != null) {
			for (s in sessions) {
				Sys.setCwd(s.plan.runDir);
				Selection.useTests(s.cfg.tests);
				// Every build that compiles a mutant tests it, one that another build killed included: the status is printed for each build.
				var mine = Builds.only(s.built, onlyIds);
				s.results = inBuild(s.name, () -> Mutants.run(s.plan, mine, Mutants.timeout(s.load.seconds, s.cfg), said(s), s.reached, s.selected, ignores, s.load.workers, null, s.load));
			}
			var named = Builds.merge(only, [for (s in sessions) s]);
			Saved.clean(root);
			return Only.status(named);
		}
		// Incremental: the results of an earlier run whose key still holds are taken, not run (`incremental.md`; `Incremental`).
		var incremental = (options != null && options.incremental == true) || cfg.incremental;
		var stored = new Map<String, Dynamic>();
		var keys:Array<Map<String, String>> = [];
		var reuse:Array<Map<String, Dynamic>> = [];
		var reusedLine:Null<String> = null;
		if (incremental) {
			stored = Incremental.read(root);
			var context = Incremental.context(dir);
			var force = options != null && options.force == true;
			for (s in sessions) {
				var k = Incremental.keys(dir, context, s, ignores);
				keys.push(k);
				reuse.push(force ? new Map() : Incremental.reusable(stored, s, k));
			}
			// A mutant is reused when every build that has it has its result.
			var present = [for (s in sessions) [for (m in s.built.mutants) m.id => true]];
			var reused = 0;
			for (m in built.mutants) {
				var all = true;
				for (i in 0...sessions.length)
					if (present[i].exists(m.id) && !reuse[i].exists(m.id))
						all = false;
				if (all)
					reused++;
			}
			reusedLine = 'hxmutate: ${built.mutants.length} mutants: $reused results reused, ${built.mutants.length - reused} to run';
		}
		function reusedIn(s:Session, id:String):Bool {
			var i = sessions.indexOf(s);
			return incremental && i >= 0 && reuse[i].exists(id);
		}
		var saved:Saved;
		var left = 0;
		var leftMutants = -1;
		var announceWorkers = 1;
		if (!several) {
			var s = sessions[0];
			var runs = Mutants.runs(built, s.reached, s.selected, ignores);
			saved = Saved.open(root, dir, options, compiledFiles, built.mutants.length - runs, built.mutants.length, print);
			left = incremental ? Lambda.count(built.mutants, m -> Mutants.runnable(m, s.reached, s.selected, ignores) && !reusedIn(s, m.id) && !saved.has(m.id)) : runs - Std.int(Math.min(saved.count, runs));
			announceWorkers = s.load.workers;
		} else {
			// A mutant is done when every build that runs it has its result, or one of them killed it.
			function jobs(s:Session):Array<ManifestEntry>
				return [for (m in s.built.mutants) if (Builds.runs(s, m, ignores)) m];
			var needed = new Map<String, Bool>();
			for (s in sessions)
				for (m in jobs(s))
					needed.set(m.id, true);
			var total = built.mutants.length;
			var decided = total - Lambda.count(needed);
			function finished(saved:Saved, id:String):Bool {
				for (s in sessions) {
					var m = Lambda.find(s.built.mutants, m -> m.id == id);
					if (m == null || !Builds.runs(s, m, ignores))
						continue;
					var r = saved.scope(s.name).get(id);
					if (r == null)
						return false;
					if (r.status == "Killed")
						return true;
				}
				return true;
			}
			saved = Saved.open(root, dir, options, compiledFiles, decided, total, print, sv -> decided + Lambda.count({iterator: () -> needed.keys()}, id -> finished(sv, id)));
			var distinct = new Map<String, Bool>();
			for (s in sessions) {
				var mine = [for (m in jobs(s)) if (!saved.scope(s.name).has(m.id) && !reusedIn(s, m.id)) m];
				for (m in mine)
					distinct.set(m.id, true);
				left += mine.length;
				announceWorkers = Std.int(Math.max(announceWorkers, s.load.workers));
			}
			leftMutants = Lambda.count(distinct);
		}
		if (reusedLine != null)
			print(reusedLine);
		print(Mutants.announce(left, leftMutants));
		var estimate = new Estimate(left, announceWorkers);
		for (s in sessions) {
			Sys.setCwd(s.plan.runDir);
			Selection.useTests(s.cfg.tests);
			var mine = Builds.notKilled(s.built, killed);
			s.results = inBuild(s.name, () -> Mutants.run(s.plan, mine, Mutants.timeout(s.load.seconds, s.cfg), said(s), s.reached, s.selected, ignores, s.load.workers, saved.scope(s.name), s.load, incremental ? reuse[sessions.indexOf(s)] : null, estimate));
			Builds.addKilled(s, killed);
		}
		var results = Builds.merge(built, sessions);
		var fnOf = new Map<String, String>();
		for (m in built.mutants)
			if (m.fn != null)
				fnOf.set(m.id, m.fn.name);
		for (r in results)
			if (fnOf.exists(r.id))
				r.functionName = fnOf.get(r.id);
		var firstLine = new Map<String, Int>();
		for (m in built.mutants)
			if (m.fn != null)
				firstLine.set(m.id, m.fn.first);

		var sources = new Map<String, String>();
		for (r in results)
			if (!sources.exists(r.file))
				sources.set(r.file, try File.getContent(dir + "/" + r.file) catch (_:Dynamic) "");
		var testFiles:Dynamic = null;
		var sets = [for (s in sessions) if (s.selected != null) {build: s.name, selected: s.selected}];
		if (sets.length > 0)
			testFiles = TestFiles.buildAll(sets);
		var conditions = new Map<String, Conditions>();
		for (r in results)
			if (r.status == "Survived" || r.status == "NoCoverage") {
				if (!conditions.exists(r.file))
					conditions.set(r.file, new Conditions(sources.get(r.file)));
				r.onlyWhen = conditions.get(r.file).levels(firstLine.get(r.id), r.location.start.line);
			}
		var report = Report.build(dir, results, sources, testFiles);
		var reportDir = sessions[0].plan.reportDir;
		mkdirs(reportDir);
		// A part writes its own file and no page: `haxelib run hxmutate merge` makes the page from all the parts.
		var shown = part == null ? "mutation.html" : Shard.fileName(part);
		File.saveContent(reportDir + "/" + (part == null ? "mutation.json" : shown), Report.json(report));
		if (part == null)
			File.saveContent(reportDir + "/mutation.html", Report.html(report));
		var survivorBuilds = [for (s in sessions) {name: s.name, mutants: s.built.mutants, coverage: s.coverage == null ? null : CoverageFile.read(s.coverage)}];
		Survivors.write(reportDir + "/" + (part == null ? "survivors.txt" : Shard.survivorsName(part)), results, built.mutants, sources, null, survivorBuilds);
		// With `incremental` the results stay in the working folder for the next run; without it a results file that is there is left alone.
		var entries:Null<Map<String, Dynamic>> = null;
		if (incremental) {
			entries = new Map();
			// A run of some files only (`--mutate`) or of one part (`--shard`) leaves the results of the others as they were.
			if (part != null || (options != null && options.mutate != null))
				for (k in stored.keys())
					entries.set(k, stored.get(k));
			for (i in 0...sessions.length)
				if (sessions[i].results != null)
					for (r in sessions[i].results) {
						var key = keys[i].get(r.id);
						if (key != null)
							entries.set(Incremental.scope(sessions[i].name, r.id), Incremental.entry(r, key));
					}
		}
		Incremental.finish(root, entries, () -> removeDir(root));

		var counts = Report.counts(results);
		for (line in Report.summary(counts, sessions[0].plan.reportDirName + "/" + shown, Lambda.exists(sessions, s -> s.coverage != null), Report.timeoutSeconds(results)))
			print(line);

		if (unnamed > 0)
			print(Ignore.unnamedLine(unnamed));

		var score = Report.score(counts);
		// A part's score is of part of the mutants: `thresholds.break` is checked when the parts are merged.
		if (part == null && cfg.breakAt != null && score != null && score < cfg.breakAt) {
			printError('hxmutate: mutation score ${Report.formatScore(score)} is below thresholds.break, ${cfg.breakAt}');
			return 1;
		}
		return 0;
	}

	/** Runs `f`, and with several builds says which build a Failure came from. **/
	static function inBuild<T>(name:Null<String>, f:() -> T):T {
		if (name == null)
			return f();
		try {
			return f();
		} catch (e:Failure) {
			throw new Failure('build $name: ${e.message}');
		}
	}

	/** The ids of the mutants the baseline reached, from the coverage file it wrote. **/
	static function reachedBy(coverage:String, mutants:Array<ManifestEntry>, noTest:Bool):Map<String, Bool> {
		var data = CoverageFile.read(coverage);
		// The program ran and its framework reported no test (already warned of): no test reached any mutant, so each is NoCoverage.
		if (data == null && noTest)
			return new Map();
		if (data == null)
			throw new Failure('the baseline recorded no coverage: the tests ran no code of the mutated build (coverageAnalysis "off" runs every mutant anyway)');
		return Reach.reached(mutants, data);
	}

	/**
		`--list`: one line per mutant, `ID FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT`, with
		` CompileError` at the end when the mutant doesn't type-check, then the count
		(`2 mutants in 1 file`). A line break in the original or the replacement is shown as a space.
	**/
	static function listLines(dir:String, mutants:Array<ManifestEntry>):Array<String> {
		var sources = new Map<String, Array<String>>();
		var lines:Array<String> = [];
		var files:Array<String> = [];
		for (m in mutants) {
			if (!sources.exists(m.file))
				sources.set(m.file, try File.getContent(dir + "/" + m.file).replace("\r", "").split("\n") catch (_:Dynamic) []);
			var original = shown(sources.get(m.file), m.location, m.original);
			var text = '${m.id} ${m.file}:${m.location.start.line}:${m.location.start.column} ${m.mutatorName} $original -> ${spaced(m.replacement)}';
			lines.push(m.excluded ? text + " CompileError" : text);
			if (files.indexOf(m.file) < 0)
				files.push(m.file);
		}
		var n = mutants.length;
		lines.push('$n ' + (n == 1 ? "mutant" : "mutants") + ' in ${files.length} ' + (files.length == 1 ? "file" : "files"));
		return lines;
	}

	/** The source between two positions (lines from 1, columns from 1, the end exclusive). **/
	public static function code(lines:Array<String>, loc:{start:{line:Int, column:Int}, end:{line:Int, column:Int}}):String {
		function line(n:Int):String
			return n >= 1 && n <= lines.length ? lines[n - 1] : "";
		if (loc.start.line == loc.end.line)
			return spaced(line(loc.start.line).substring(loc.start.column - 1, loc.end.column - 1));
		var parts = [line(loc.start.line).substr(loc.start.column - 1)];
		for (n in loc.start.line + 1...loc.end.line)
			parts.push(line(n));
		parts.push(line(loc.end.line).substr(0, loc.end.column - 1));
		return spaced(parts.join("\n"));
	}

	static var directive = ~/(^|\s)#(if|elseif|else|end)(\s|\(|$)/;

	/**
		The code of a mutant as the reports show it: the source between its positions, or, when that holds `#if` lines,
		`original`, the code of the branch that was compiled (`precision.md`, "The code that was compiled").
	**/
	public static function shown(lines:Array<String>, loc:{start:{line:Int, column:Int}, end:{line:Int, column:Int}}, original:Null<String>):String {
		var text = code(lines, loc);
		return original != null && directive.match(text) ? spaced(original) : text;
	}
	/** The text with each line trimmed and the lines joined by a space, and nothing else. **/
	public static function spaced(text:String):String {
		return [for (p in text.replace("\r", "").split("\n")) if (p.trim() != "") p.trim()].join(" ");
	}

	/** Takes the working folder away when a run stops before the end, but not the saved results (see `Saved`); the report folder is only made once there is a report. **/
	static function leaveNothing(projectDir:String):Void {
		try Saved.clean(Paths.normalize(FileSystem.fullPath(projectDir)) + "/" + Config.workFolder(Paths.normalize(FileSystem.fullPath(projectDir)))) catch (_:Dynamic) {}
	}

	/** The message of a run with no mutants: how many files `mutate` matches in the project folder. **/
	static function nothingToMutate(dir:String, cfg:Settings, several = false):String {
		var matched = Manifest.matching(dir, cfg.mutate).length;
		var msg = "nothing to mutate: mutate matches " + matched + (matched == 1 ? " file" : " files");
		return matched == 0 ? msg : msg + (several ? ", but no test build compiles any of them" : ", but the test build compiles none of them");
	}

	static function mkdirs(path:String):Void {
		if (!FileSystem.exists(path))
			FileSystem.createDirectory(path);
	}

	static function removeDir(path:String):Void {
		hxmutate.Files.deleteExcept(path, Lime.cppFolders(path).concat(Kept.folders(path)));
	}
}
