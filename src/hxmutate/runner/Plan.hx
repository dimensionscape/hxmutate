package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.runner.Exec.ExecResult;
import hxmutate.Paths;
import hxmutate.runner.Config.Settings;
import sys.FileSystem;

/** A program and its arguments: what `Exec.run` starts. **/
typedef Command = {
	program:String,
	args:Array<String>,
	/** The folder to start in; none means the folder the run is in. **/
	?cwd:String
}

/**
	What one run does and where: the folders, the files the parts meet in, and the two commands
	the rest of the run starts. Items A1 and A2 change how this is worked out (the hxml's folder, a
	compiled build, `run`); `Build`, `Baseline` and `Mutants` only start the commands.
**/
typedef PlanData = {
	/** The project folder, absolute, forward slashes. **/
	dir:String,
	/** The folder the build and the tests run in (`dir` of the configuration), absolute. **/
	runDir:String,
	/** `reportDir` from the configuration, as written (the summary shows it so). **/
	reportDirName:String,
	/** Where the report goes, absolute. **/
	reportDir:String,
	/** hxmutate's working folder: `.hxmutate` in the project folder. **/
	workDir:String,
	/** The settings file (see `MutatorSettings`). **/
	settingsPath:String,
	/** The manifest (see `Manifest`). **/
	manifestPath:String,
	/** Builds with every mutant and stops before running or writing anything: the type-check. **/
	typeCheck:Command,
	/** One test run: the commands in order, the run ends at the first that fails. Each run of the tests, baseline and mutants alike, is these with `HXMUTATE_ACTIVE` set (see `Plan.runTests`). **/
	test:Array<Command>,
	/** The hxml without its `--cmd` lines, to write to `path` before the build: for a Neko build kept between runs. **/
	buildHxml:Null<{path:String, text:String}>
}

class Plan {
	/** The plan for the project in `dir`, with hxmutate's own sources in `libDir/src`. **/
	public static function make(dir:String, cfg:Settings, libDir:String):PlanData {
		var reportDir = Path.isAbsolute(cfg.reportDir) ? cfg.reportDir : dir + "/" + cfg.reportDir;
		var runDir = Path.isAbsolute(cfg.dir) ? Paths.normalize(cfg.dir) : Paths.normalize(Path.normalize(dir + "/" + cfg.dir));
		var workDir = dir + "/.hxmutate";
		var settingsPath = workDir + "/settings.json";
		var manifestPath = workDir + "/mutants.json";
		var lib = Paths.normalize(FileSystem.fullPath(libDir)) + "/src";

		function haxeArgs(extra:Array<String>, hxml:String):Array<String> {
			return ["-cp", lib, "-D", "hxmutate_settings=" + settingsPath, "--macro", "hxmutate.Mutator.apply()", "--macro", "hxmutate.UtestHook.install()"].concat(extra).concat([hxml]);
		}

		if (cfg.lime != null)
			return {
				dir: dir,
				runDir: runDir,
				reportDirName: cfg.reportDir,
				reportDir: reportDir,
				workDir: workDir,
				settingsPath: settingsPath,
				manifestPath: manifestPath,
				typeCheck: Lime.build(cfg, workDir, settingsPath, lib),
				test: Lime.test(cfg, runDir, workDir),
				buildHxml: null
			};

		var analysis = Hxml.analyse(Hxml.read(cfg.hxml, runDir));
		var kept = analysis.neko != null;
		if (cfg.run != null && !kept)
			throw new Failure('${Config.FILE}: field "run" needs a build that is kept between runs, and ${cfg.hxml} has no -neko line');
		var copy = workDir + "/build.hxml";
		var test:Array<Command> = if (cfg.run != null) [{program: cfg.run[0], args: cfg.run.slice(1)}] else if (!kept) [{program: "haxe", args: haxeArgs([], cfg.hxml)}] else if (analysis.cmds.length > 0) [for (c in analysis.cmds) command(c)] else [{program: "neko", args: [analysis.neko]}];

		return {
			dir: dir,
			runDir: runDir,
			reportDirName: cfg.reportDir,
			reportDir: reportDir,
			workDir: workDir,
			settingsPath: settingsPath,
			manifestPath: manifestPath,
			typeCheck: {program: "haxe", args: kept ? haxeArgs([], copy) : haxeArgs(["--no-output"], cfg.hxml)},
			test: test,
			buildHxml: kept ? {path: copy, text: analysis.build} : null
		};
	}

	static function command(line:String):Command {
		var parts = Hxml.splitCommand(line);
		if (parts.length == 0)
			throw new Failure("an empty --cmd line in the hxml");
		return {program: parts[0], args: parts.slice(1)};
	}

	/**
		One test run: starts the plan's commands in order, giving them `timeout` seconds in all. Stops at the first that fails or times out.
		`env` is the run's own environment variables (a mutant's id, its worker, its files): see `Exec.run`.
	**/
	public static function runTests(plan:PlanData, ?timeout:Float, ?env:Map<String, String>):ExecResult {
		var total:ExecResult = {code: 0, timedOut: false, stdout: "", stderr: "", seconds: 0};
		for (c in plan.test) {
			var left = timeout == null ? null : Math.max(0.001, timeout - total.seconds);
			var r = Exec.run(c.program, c.args, left, c.cwd, env);
			total = {code: r.code, timedOut: r.timedOut, stdout: total.stdout + r.stdout, stderr: total.stderr + r.stderr, seconds: total.seconds + r.seconds};
			if (r.code != 0)
				break;
		}
		return total;
	}
}
