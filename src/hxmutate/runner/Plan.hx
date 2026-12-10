package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.runner.Exec.ExecResult;
import hxmutate.runner.Hxml.Analysis;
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
<<<<<<< yours
	/** The hxml without its `--cmd` lines, to write to `path` before the build: for a Neko or JS build kept between runs. **/
	buildHxml:Null<{path:String, text:String}>
=======
	/** The hxml without its `--cmd` lines, to write to `path` before the build: for a Neko build kept between runs. **/
	buildHxml:Null<{path:String, text:String}>,
	/** The folder an hxcpp build writes (absolute): it holds the generated C++ and the compiler's object files, and is kept between runs. Null for other builds. **/
	cppDir:Null<String>,
	/** The program a kept build makes, when the tests run it with no `--cmd` line: absolute. **/
	program:Null<String>
>>>>>>> theirs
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
				buildHxml: null,
				cppDir: null,
				program: null
			};

		var analysis = Hxml.analyse(Hxml.read(cfg.hxml, runDir));
<<<<<<< yours
		var kept = analysis.neko != null || analysis.js != null;
=======
		var kept = analysis.kind != null;
>>>>>>> theirs
		if (cfg.run != null && !kept)
<<<<<<< yours
			throw new Failure('${Config.FILE}: field "run" needs a build that is kept between runs, and ${cfg.hxml} has no -neko or -js line');
		if (analysis.js != null)
			Js.needNode(analysis.js, cfg.hxml);
=======
			throw new Failure('${Config.FILE}: field "run" needs a build that is kept between runs, and ${cfg.hxml} has no -neko or -cpp line');
		var cppDir = analysis.kind == "cpp" ? Paths.normalize(Path.isAbsolute(analysis.out) ? analysis.out : Path.normalize(runDir + "/" + analysis.out)) : null;
		var program = kept ? builtProgram(analysis, cppDir) : null;
>>>>>>> theirs
		var copy = workDir + "/build.hxml";
<<<<<<< yours
		var test:Array<Command> = if (cfg.run != null) [{program: cfg.run[0], args: cfg.run.slice(1)}] else if (!kept) [{program: "haxe", args: haxeArgs([], cfg.hxml)}] else if (analysis.cmds.length > 0) [for (c in analysis.cmds) command(c)] else if (analysis.js != null) [Js.test(analysis.js)] else [{program: "neko", args: [analysis.neko]}];
=======
		var test:Array<Command> = if (cfg.run != null) [{program: cfg.run[0], args: cfg.run.slice(1)}] else if (!kept) [{program: "haxe", args: haxeArgs([], cfg.hxml)}] else if (analysis.cmds.length > 0) [for (c in analysis.cmds) command(c)] else if (analysis.kind == "neko") [{program: "neko", args: [analysis.out]}] else [{program: program, args: []}];
>>>>>>> theirs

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
			buildHxml: kept ? {path: copy, text: analysis.build} : null,
			cppDir: cppDir,
			program: program
		};
	}

	/**
		The program an hxcpp build leaves in its folder: the main class's name, with `-debug` after it for
		a debug build, and `.exe` on Windows. Null for a Neko build, which `neko` runs, and for an hxml with
		no `-main` (its `--cmd` lines say what runs).
	**/
	static function builtProgram(analysis:Analysis, cppDir:Null<String>):Null<String> {
		if (cppDir == null)
			return null;
		if (analysis.main == null) {
			if (analysis.cmds.length == 0)
				throw new Failure("the hxml has -cpp but no -main and no --cmd line: hxmutate can't tell which program to run");
			return null;
		}
		return cppDir + "/" + analysis.main + (analysis.debug ? "-debug" : "") + (Sys.systemName() == "Windows" ? ".exe" : "");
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
