package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Paths;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.Command;
import sys.FileSystem;

using StringTools;

/**
	A project built from a Lime project file (`lime.md`). One `lime build` makes the build with every
	mutant in it, in `.hxmutate/build/`; each test run starts the program that `lime display
	--output-file` names, or for `html5` opens the page in that file's folder in a browser (`Browser`). hxmutate's macros and class path go in on Lime's command line, so the project
	file stays as it is.
**/
class Lime {
	/** The folder under `.hxmutate` that the build goes into. **/
	public static inline var BUILD = "build";

	/** The Lime targets that hxcpp builds for the machine they are named after. **/
	public static final native = ["windows", "linux", "mac"];

	/** The native Lime target of this machine. **/
	public static function machine():String {
		return switch Sys.systemName() {
			case "Windows": "windows";
			case "Mac": "mac";
			default: "linux";
		}
	}

	/**
		The line said once before the baseline: on Windows and macOS each test run of a Lime build opens a window,
		several at a time. Null on Linux, for an `html5` build (a headless browser), with `run`, or with `SDL_VIDEODRIVER` in `env`.
	**/
	public static function windowTip(cfg:Settings, ?on:String):Null<String> {
		var here = on == null ? machine() : on;
		if (cfg.lime == null || here == "linux" || cfg.lime.target == "html5" || cfg.run != null || cfg.env.exists("SDL_VIDEODRIVER"))
			return null;
		return 'hxmutate: each test run opens a window. If your tests don\x27t need one (a program that draws with OpenGL does), add "env": {"SDL_VIDEODRIVER": "dummy"} to hxmutate.json';
	}

	/** Stops a run whose `lime.target` is a native target of another machine. **/
	public static function needThisMachine(cfg:Settings, ?on:String):Void {
		var target = cfg.lime.target;
		var here = on == null ? machine() : on;
		if (native.indexOf(target) >= 0 && target != here)
			throw new Failure('${Config.FILE}: field "lime.target" is "$target", which only builds and runs on a ${target == "mac" ? "Mac" : target == "windows" ? "Windows" : "Linux"} machine, and this machine is ${here == "mac" ? "a Mac" : here == "windows" ? "Windows" : "Linux"}: use "$here"');
	}

	/** The folder hxcpp writes the C++ and its object files in, for a native target (absolute); null for other targets. **/
	public static function cppDir(cfg:Settings, workDir:String):Null<String> {
		return native.indexOf(cfg.lime.target) < 0 ? null : buildDir(workDir) + "/" + cfg.lime.target + "/obj";
	}

	/**
		The C++ folders of native builds under `workDir`, which a run leaves in place: the object files
		in them are what a second run doesn't compile again. With several builds each has a folder under `workDir`.
	**/
	public static function cppFolders(workDir:String):Array<String> {
		var found = own(workDir);
		if (FileSystem.exists(workDir) && FileSystem.isDirectory(workDir))
			for (f in FileSystem.readDirectory(workDir))
				if (f != BUILD && FileSystem.isDirectory(workDir + "/" + f))
					found = found.concat(own(workDir + "/" + f));
		return found;
	}

	static function own(workDir:String):Array<String> {
		var found = [];
		var build = buildDir(workDir);
		if (!FileSystem.exists(build) || !FileSystem.isDirectory(build))
			return found;
		for (t in native)
			if (FileSystem.exists(build + "/" + t + "/obj/Build.xml"))
				found.push(build + "/" + t + "/obj");
		return found;
	}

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

	/** The arguments of the `haxelib` that writes in `folder` what a build is made from, and compiles nothing (`LimeInputs`). **/
	public static function update(cfg:Settings, folder:String):Array<String> {
		return ["run", "lime", "update"].concat(common(cfg)).concat(["--app-path=" + folder]);
	}

	/**
		The files of a build that its test runs use, in the build's folder: all but the `obj` folder, which holds what
		the compiler made them from.
	**/
	public static function built(workDir:String):Array<String> {
		var build = buildDir(workDir);
		return LimeInputs.under(build, p -> p.endsWith("/obj") && Path.directory(Path.directory(p)) == build);
	}

	/**
		The test run: the program `lime display --output-file` names, started in its folder; or
		`run` of the configuration (also started there). Asks Lime now, so a project it can't read stops the run early.
	**/
	public static function test(cfg:Settings, runDir:String, workDir:String):Array<Command> {
		var file = outputFile(cfg, runDir, workDir);
		if (cfg.lime.target == "html5") {
			if (cfg.run != null)
				throw new Failure('${Config.FILE}: field "run" does not go with "lime.target" "html5": the tests run in a browser, which opens the page of the build');
			return [Browser.command(cfg.browser, Path.directory(file), workDir + "/browser")];
		}
		return testRun(cfg, file);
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
		var r = Exec.run("haxelib", args, 120, runDir, Setup.environment(cfg.env));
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
