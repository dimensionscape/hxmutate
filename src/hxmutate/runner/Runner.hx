package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Glob;
import hxmutate.Manifest;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.Paths;
import hxmutate.UtestHook;
import hxmutate.rt.Env;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Config.Settings;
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
			Watchdog.stop();
			Sys.setCwd(cwd);
			return status;
		} catch (f:Failure) {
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
		var cfg = Config.load(dir);
		if (options != null && options.mutate != null)
			cfg.mutate = options.mutate;
		if (options != null && options.tests != null)
			cfg.tests = options.tests;
		if (options != null && options.concurrency != null)
			cfg.concurrency = options.concurrency;
		var workers = cfg.concurrency != null ? cfg.concurrency : Cpu.defaultWorkers();

		// Once, in `dir`, before the build: it may write the files the build reads (`projects.md`).
		Setup.prepare(Paths.normalize(Path.isAbsolute(cfg.dir) ? cfg.dir : Path.normalize(dir + "/" + cfg.dir)), cfg.prepare, Setup.environment(cfg.env));
		var plan = Plan.make(dir, cfg, libDir);
		Sys.setCwd(plan.runDir);
		try {
			mkdirs(plan.workDir);
			if (plan.buildHxml != null)
				File.saveContent(plan.buildHxml.path, plan.buildHxml.text);
		} catch (e:Dynamic) {
			throw new Failure('can\'t create ${plan.reportDir}: $e');
		}

		Sys.putEnv(Env.ACTIVE, "");
		// A test program that is left running is stopped with the run: the compiled one is in the build folder.
		Watchdog.start(plan.cppDir == null ? [plan.workDir] : [plan.workDir, plan.cppDir]);
		var built = Build.run(plan, cfg);
		if (built.mutants.length == 0)
			throw new Failure(nothingToMutate(dir, cfg));
		if (plan.program != null && plan.test.length == 1 && plan.test[0].program == plan.program && !FileSystem.exists(plan.program))
			throw new Failure('the build made no program at ${plan.program}: hxmutate runs it when nothing else says what to run');
		if (options != null && options.list) {
			for (line in listLines(dir, built.mutants))
				print(line);
			Saved.clean(plan.workDir);
			return 0;
		}
		var ignores = Ignore.reasons(cfg);
		var unnamed = Ignore.unnamed(cfg, built);
		var only = options == null || options.only == null ? null : Only.select(built, options.only);
		var compiled = Manifest.readData(plan.manifestPath);
		if (compiled != null && compiled.files != null) {
			var outside = Manifest.notInBuild(dir, cfg.mutate, compiled.files);
			if (outside > 0)
				print('hxmutate: $outside files match mutate but are not in the test build');
		}
		var coverage = cfg.coverageAnalysis == "off" ? null : plan.workDir + "/coverage.txt";
		if (cfg.tests.length > 0 && !FileSystem.exists(plan.workDir + "/" + UtestHook.FRAMEWORK))
			throw new Failure('tests (or --tests) needs a test framework hxmutate knows, and the build has none');
		Selection.beforeBaseline(plan, cfg.tests);
		var baselineSeconds = Baseline.run(plan, cfg.dryRunTimeoutMinutes, coverage);
		Baseline.warnIfNoTest(plan, print);
		var depends = Selection.afterBaseline(plan);
		var reached = coverage == null ? null : reachedBy(coverage, built.mutants);
		var selected = coverage == null ? null : Selection.prepare(plan, cfg, built, CoverageFile.read(coverage), baselineSeconds, depends, print);
		// With several workers: the tests run all at once first, and that sets the timeouts (`Load`).
		var load = Load.round(plan, cfg, Mutants.runs(only != null ? only : built, reached, selected, ignores), workers, baselineSeconds, selected != null, print);
		workers = load.workers;
		var timeout = Mutants.timeout(load.seconds, cfg);
		if (only != null) {
			var named = Mutants.run(plan, only, timeout, print, reached, selected, ignores, workers, null, load);
			Saved.clean(plan.workDir);
			return Only.status(named);
		}
		var runs = Mutants.runs(built, reached, selected, ignores);
		var saved = Saved.open(plan.workDir, dir, options, compiled == null || compiled.files == null ? [] : compiled.files, built.mutants.length - runs, built.mutants.length, print);
		print(Mutants.announce(runs - Std.int(Math.min(saved.count, runs)), baselineSeconds, workers, plan.cppDir != null));
		var results = Mutants.run(plan, built, timeout, print, reached, selected, ignores, workers, saved, load);

		var sources = new Map<String, String>();
		for (r in results)
			if (!sources.exists(r.file))
				sources.set(r.file, try File.getContent(dir + "/" + r.file) catch (_:Dynamic) "");
		var testFiles:Dynamic = null;
		if (selected != null) {
			TestFiles.coveredBy(results, selected);
			testFiles = TestFiles.build(selected);
		}
		var report = Report.build(dir, results, sources, testFiles);
		mkdirs(plan.reportDir);
		File.saveContent(plan.reportDir + "/mutation.json", Report.json(report));
		File.saveContent(plan.reportDir + "/mutation.html", Report.html(report));
		Survivors.write(plan.reportDir + "/survivors.txt", results, built.mutants, sources, coverage == null ? null : CoverageFile.read(coverage));
		removeDir(plan.workDir);

		var counts = Report.counts(results);
		for (line in Report.summary(counts, plan.reportDirName + "/mutation.html", coverage != null, Report.timeoutSeconds(results)))
			print(line);

		if (unnamed > 0)
			print(Ignore.unnamedLine(unnamed));

		var score = Report.score(counts);
		if (cfg.breakAt != null && score != null && score < cfg.breakAt) {
			printError('hxmutate: mutation score ${Report.formatScore(score)} is below thresholds.break, ${cfg.breakAt}');
			return 1;
		}
		return 0;
	}

	/** The ids of the mutants the baseline reached, from the coverage file it wrote. **/
	static function reachedBy(coverage:String, mutants:Array<ManifestEntry>):Map<String, Bool> {
		var data = CoverageFile.read(coverage);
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
			var original = code(sources.get(m.file), m.location);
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

	/** The text with each line trimmed and the lines joined by a space, and nothing else. **/
	public static function spaced(text:String):String {
		return [for (p in text.replace("\r", "").split("\n")) if (p.trim() != "") p.trim()].join(" ");
	}

	/** Takes the working folder away when a run stops before the end, but not the saved results (see `Saved`); the report folder is only made once there is a report. **/
	static function leaveNothing(projectDir:String):Void {
		try Saved.clean(Paths.normalize(FileSystem.fullPath(projectDir)) + "/.hxmutate") catch (_:Dynamic) {}
	}

	/** The message of a run with no mutants: how many files `mutate` matches in the project folder. **/
	static function nothingToMutate(dir:String, cfg:Settings):String {
		var matched = Manifest.matching(dir, cfg.mutate).length;
		var msg = "nothing to mutate: mutate matches " + matched + (matched == 1 ? " file" : " files");
		return matched == 0 ? msg : msg + ", but the test build compiles none of them";
	}

	static function mkdirs(path:String):Void {
		if (!FileSystem.exists(path))
			FileSystem.createDirectory(path);
	}

	static function removeDir(path:String):Void {
		hxmutate.Files.deleteExcept(path, Lime.cppFolders(path));
	}
}
