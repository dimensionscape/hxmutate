package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Paths;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.Command;

using StringTools;

/**
	A project built from a Lime project file (`lime.md`). One `lime build` makes the build with every
	mutant in it, in `.hxmutate/build/`; each test run starts the program that `lime display
	--output-file` names. hxmutate's macros and class path go in on Lime's command line, so the project
	file stays as it is.
**/
class Lime {
	/** The folder under `.hxmutate` that the build goes into. **/
	public static inline var BUILD = "build";

	/** The Lime command that builds: `haxelib run lime build [PROJECT] TARGET ARGS...` plus what hxmutate adds. **/
	public static function build(cfg:Settings, workDir:String, settingsPath:String, lib:String):Command {
		return {
			program: "haxelib",
			args: ["run", "lime", "build"].concat(common(cfg)).concat([
				"--app-path=" + buildDir(workDir),
				"--source=" + lib,
				"--haxeflag=--macro hxmutate.Mutator.apply()",
				"--haxeflag=--macro hxmutate.UtestHook.install()",
				"-Dhxmutate_settings=" + settingsPath
			])
		};
	}

	/**
		The test run: the program `lime display --output-file` names, started in its folder; or
		`run` of the configuration (also started there). Asks Lime now, so a project it can't read stops the run early.
	**/
	public static function test(cfg:Settings, runDir:String, workDir:String):Array<Command> {
		return testRun(cfg, outputFile(cfg, runDir, workDir));
	}

	/** The test run for the program at `file`. **/
	public static function testRun(cfg:Settings, file:String):Array<Command> {
		var folder = Path.directory(file);
		if (cfg.run != null)
			return [{program: cfg.run[0], args: cfg.run.slice(1), cwd: folder}];
		return [{program: file, args: [], cwd: folder}];
	}

	/** The Lime arguments that name the project and the target, then the user's own. **/
	static function common(cfg:Settings):Array<String> {
		var lime = cfg.lime;
		return (lime.project == null ? [] : [lime.project]).concat([lime.target]).concat(lime.args);
	}

	static function buildDir(workDir:String):String {
		return workDir + "/" + BUILD;
	}

	/** The file `lime display TARGET --output-file` prints, absolute. **/
	static function outputFile(cfg:Settings, runDir:String, workDir:String):String {
		var args = ["run", "lime", "display"].concat(common(cfg)).concat(["--app-path=" + buildDir(workDir), "--output-file"]);
		var r = Exec.run("haxelib", args, 120, runDir);
		var lines = [for (l in r.stdout.replace("\r", "").split("\n")) if (l.trim() != "") l.trim()];
		if (r.timedOut || r.code != 0 || lines.length == 0)
			throw new Failure('lime display ${cfg.lime.target} --output-file failed${r.timedOut ? ": it ran for more than 2 minutes" : ""}:\n' + tail(r.stdout + "\n" + r.stderr));
		var file = lines[lines.length - 1];
		return Paths.normalize(Path.isAbsolute(file) ? file : Path.join([runDir, file]));
	}

	static function tail(text:String, lines = 20):String {
		var all = text.trim().split("\n");
		return all.slice(Std.int(Math.max(0, all.length - lines))).join("\n");
	}
}
