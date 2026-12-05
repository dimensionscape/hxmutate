package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Paths;
import hxmutate.runner.Config.Settings;
import sys.FileSystem;

/** A program and its arguments: what `Exec.run` starts. **/
typedef Command = {
	program:String,
	args:Array<String>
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
	/** One test run. Each run of the tests, baseline and mutants alike, is this with `HXMUTATE_ACTIVE` set. **/
	test:Command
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

		function haxeArgs(extra:Array<String>):Array<String> {
			return ["-cp", lib, "-D", "hxmutate_settings=" + settingsPath, "--macro", "hxmutate.Mutator.apply()"].concat(extra).concat([cfg.hxml]);
		}

		return {
			dir: dir,
			runDir: runDir,
			reportDirName: cfg.reportDir,
			reportDir: reportDir,
			workDir: workDir,
			settingsPath: settingsPath,
			manifestPath: manifestPath,
			typeCheck: {program: "haxe", args: haxeArgs(["--no-output"])},
			test: {program: "haxe", args: haxeArgs([])}
		};
	}
}
