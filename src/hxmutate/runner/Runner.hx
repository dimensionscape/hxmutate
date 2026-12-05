package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.Glob;
import hxmutate.Manifest;
import hxmutate.Paths;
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
		`options` are the command line's (see `Cli`); none is used yet.
	**/
	public static function run(projectDir:String, libDir:String, ?print:String->Void, ?printError:String->Void, ?options:Options):Int {
		if (print == null)
			print = Sys.println;
		if (printError == null)
			printError = s -> Sys.stderr().writeString(s + "\n");
		var cwd = Sys.getCwd();
		try {
			var status = runIn(projectDir, libDir, print, printError);
			Sys.setCwd(cwd);
			return status;
		} catch (f:Failure) {
			Sys.setCwd(cwd);
			leaveNothing(projectDir);
			Sys.putEnv(Env.ACTIVE, "");
			printError("hxmutate: error: " + f.message);
			return 2;
		}
	}

	static function runIn(projectDir:String, libDir:String, print:String->Void, printError:String->Void):Int {
		if (!FileSystem.exists(projectDir) || !FileSystem.isDirectory(projectDir))
			throw new Failure('no folder at $projectDir');
		var dir = Paths.normalize(FileSystem.fullPath(projectDir));
		var cfg = Config.load(dir);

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
		var built = Build.run(plan, cfg);
		if (built.mutants.length == 0)
			throw new Failure(nothingToMutate(dir, cfg));
		var compiled = Manifest.readData(plan.manifestPath);
		if (compiled != null && compiled.files != null) {
			var outside = Manifest.notInBuild(dir, cfg.mutate, compiled.files);
			if (outside > 0)
				print('hxmutate: $outside files match mutate but are not in the test build');
		}
		var baselineSeconds = Baseline.run(plan, cfg.dryRunTimeoutMinutes);
		print(Mutants.announce(Mutants.toRun(built), baselineSeconds));
		var results = Mutants.run(plan, built, Mutants.timeout(baselineSeconds, cfg), print);

		var sources = new Map<String, String>();
		for (r in results)
			if (!sources.exists(r.file))
				sources.set(r.file, try File.getContent(dir + "/" + r.file) catch (_:Dynamic) "");
		var report = Report.build(dir, results, sources);
		mkdirs(plan.reportDir);
		File.saveContent(plan.reportDir + "/mutation.json", Report.json(report));
		File.saveContent(plan.reportDir + "/mutation.html", Report.html(report));
		removeDir(plan.workDir);

		var counts = Report.counts(results);
		for (line in Report.summary(counts, plan.reportDirName + "/mutation.html"))
			print(line);

		var score = Report.score(counts);
		if (cfg.breakAt != null && score != null && score < cfg.breakAt) {
			printError('hxmutate: mutation score ${Report.formatScore(score)} is below thresholds.break, ${cfg.breakAt}');
			return 1;
		}
		return 0;
	}

	/** Takes the working folder away when a run stops before the end; the report folder is only made once there is a report. **/
	static function leaveNothing(projectDir:String):Void {
		try removeDir(Paths.normalize(FileSystem.fullPath(projectDir)) + "/.hxmutate") catch (_:Dynamic) {}
	}

	/** The message of a run with no mutants: how many files `mutate` matches in the project folder. **/
	static function nothingToMutate(dir:String, cfg:Settings):String {
		var matched = 0;
		function walk(rel:String) {
			for (f in FileSystem.readDirectory(rel == "" ? dir : dir + "/" + rel)) {
				if (f.startsWith("."))
					continue;
				var r = rel == "" ? f : rel + "/" + f;
				if (FileSystem.isDirectory(dir + "/" + r))
					walk(r);
				else if (Lambda.exists(cfg.mutate, g -> Glob.matches(g, r)))
					matched++;
			}
		}
		walk("");
		var msg = "nothing to mutate: mutate matches " + matched + (matched == 1 ? " file" : " files");
		return matched == 0 ? msg : msg + ", but the test build compiles none of them";
	}

	static function mkdirs(path:String):Void {
		if (!FileSystem.exists(path))
			FileSystem.createDirectory(path);
	}

	static function removeDir(path:String):Void {
		if (!FileSystem.exists(path))
			return;
		for (f in FileSystem.readDirectory(path)) {
			var p = path + "/" + f;
			if (FileSystem.isDirectory(p))
				removeDir(p);
			else
				FileSystem.deleteFile(p);
		}
		FileSystem.deleteDirectory(path);
	}
}
