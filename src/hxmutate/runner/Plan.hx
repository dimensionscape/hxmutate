package hxmutate.runner;

import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Reads.Read;
import hxmutate.runner.BrowserRun.Page;
import hxmutate.runner.Exec.ExecResult;
import hxmutate.runner.Hxml.Analysis;
import hxmutate.Paths;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Selection.Choice;
import hxmutate.runner.TestClock.TestLimits;
import sys.FileSystem;

/** A program and its arguments: what `Exec.run` starts. **/
typedef Command = {
	program:String,
	args:Array<String>,
	/** The folder to start in; none means the folder the run is in. **/
	?cwd:String,
	/** A test run in a browser (`BrowserRun`): the page it opens. `program` is then the browser's, and `args` aren't used. **/
	?page:Page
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
	/** hxmutate's working folder for this build: `.hxmutate` in the project folder, and with several builds `.hxmutate/NAME`. **/
	workDir:String,
	/** The working folder of the run: `.hxmutate` in the project folder. It holds the saved results, and the folder of each build. **/
	workRoot:String,
	/** The settings file (see `MutatorSettings`). **/
	settingsPath:String,
	/** The manifest (see `Manifest`). **/
	manifestPath:String,
	/** Builds with every mutant and stops before running or writing anything: the type-check. **/
	typeCheck:Command,
	/** One test run: the commands in order, the run ends at the first that fails. Each run of the tests, baseline and mutants alike, is these with `HXMUTATE_ACTIVE` set (see `Plan.runTests`). **/
	test:Array<Command>,
	/** The hxml without its `--cmd` lines, to write to `path` before the build: for a Neko, hxcpp or JS build kept between runs. **/
	buildHxml:Null<{path:String, text:String}>,
	/** The folder an hxcpp build writes (absolute): it holds the generated C++ and the compiler's object files, and is kept between runs. Null for other builds. **/
	cppDir:Null<String>,
	/** The program a kept build makes, when the tests run it with no `--cmd` line: absolute. **/
	program:Null<String>,
	/** The `env` of the configuration: set for the build and for every test run (`Setup.environment`). **/
	env:Map<String, String>,
	/** hxmutate's own sources, `libDir/src`, absolute: a build is kept only for the hxmutate that made it (`Kept`). **/
	lib:String,
	/** The hxml files and the `-resource` files of the build, absolute: what a kept build is made from besides the files the compiler read. **/
	inputs:Array<String>,
	/** The file the build writes, absolute (the program, or the page's script); null when it writes none, as with `--interp`, and for a Lime build, which writes a folder (`Lime.built`). **/
	output:Null<String>,
	/** The libraries of the hxml (`-lib NAME`, as written, `NAME:VERSION` included): which version each is now is part of what a kept build is made from. **/
	libs:Array<String>,
	/** Whether the build can be kept between runs (`Kept`): not one whose output isn't a file hxmutate can name. **/
	keepable:Bool,
	/** The build's `output` as hxmutate left it, set once it is built: a test run that ends with another file there gives no result (`Program`). Null when it isn't checked. **/
	?made:Null<Read>,
	/** The quickest test of the baseline, set with a test framework hxmutate knows: what says whether the tests still start (`Program`). **/
	?quickest:Null<Choice>,
	/** How long each test may take in a mutant's run, set after the baseline with a test framework hxmutate knows (`TestClock`). **/
	?eachTest:Null<TestLimits>
}

class Plan {
	/**
		The plan for the project in `dir`, with hxmutate's own sources in `libDir/src`. With several builds
		(`builds.md`), `cfg` is the settings of the one build called `name`, and the build has a folder of its own.
	**/
	public static function make(dir:String, cfg:Settings, libDir:String, ?name:String):PlanData {
		var reportDir = Path.isAbsolute(cfg.reportDir) ? cfg.reportDir : dir + "/" + cfg.reportDir;
		var runDir = Path.isAbsolute(cfg.dir) ? Paths.normalize(cfg.dir) : Paths.normalize(Path.normalize(dir + "/" + cfg.dir));
		var workRoot = dir + "/" + Config.workFolder(dir);
		var workDir = name == null ? workRoot : workRoot + "/" + name;
		var settingsPath = workDir + "/settings.json";
		var manifestPath = workDir + "/mutants.json";
		var lib = Paths.normalize(FileSystem.fullPath(libDir)) + "/src";

		function haxeArgs(extra:Array<String>, hxml:String):Array<String> {
			return ["-cp", lib, "-D", "hxmutate_settings=" + settingsPath, "--macro", "hxmutate.Mutator.apply()", "--macro", "hxmutate.UtestHook.install()"].concat(extra).concat([hxml]);
		}

		if (cfg.lime != null) {
			Lime.needThisMachine(cfg);
			var test = Lime.test(cfg, runDir, workDir);
			return {
				dir: dir,
				runDir: runDir,
				reportDirName: cfg.reportDir,
				reportDir: reportDir,
				workDir: workDir,
				workRoot: workRoot,
				settingsPath: settingsPath,
				manifestPath: manifestPath,
				typeCheck: Lime.build(cfg, workDir, settingsPath, lib),
				test: test,
				buildHxml: null,
				cppDir: Lime.cppDir(cfg, workDir),
				program: Lime.cppDir(cfg, workDir) != null && cfg.run == null ? test[0].program : null,
				env: cfg.env,
				lib: lib,
				inputs: [],
				output: null,
				libs: [],
				keepable: true
			};
		}

		var lines = Hxml.read(cfg.hxml, runDir);
		var analysis = Hxml.analyse(lines);
		var kept = analysis.kind != null;
		if (cfg.run != null && !kept)
			throw new Failure('${Config.FILE}: field "run" needs a build that is kept between runs, and ${cfg.hxml} has no -neko, -cpp or -js line');
		// `page` of the configuration asks for a browser: the `-js` build is served from the page's folder and opened there.
		var pageFile = cfg.page;
		var inBrowser = pageFile != null;
		if (inBrowser)
			checkPage(cfg.hxml, analysis, runDir, pageFile);
		if (analysis.kind == "js" && !inBrowser)
			Js.needNode(analysis.out, cfg.hxml);
		var cppDir = analysis.kind == "cpp" ? Paths.normalize(Path.isAbsolute(analysis.out) ? analysis.out : Path.normalize(runDir + "/" + analysis.out)) : null;
		var program = kept ? builtProgram(analysis, cppDir) : null;
		var copy = workDir + "/build.hxml";
		var output:Null<String> = switch analysis.kind {
			case "neko", "js": Paths.normalize(Path.isAbsolute(analysis.out) ? analysis.out : Path.normalize(runDir + "/" + analysis.out));
			case "cpp": program;
			default: null;
		};
		var test:Array<Command> = if (cfg.run != null) [{program: cfg.run[0], args: cfg.run.slice(1)}] else if (!kept) [{program: "haxe", args: haxeArgs([], cfg.hxml)}] else if (inBrowser) [Browser.command(cfg.browser, Path.directory(runDir + "/" + pageFile), workDir + "/browser", Path.withoutDirectory(pageFile))] else if (analysis.cmds.length > 0) [for (c in analysis.cmds) command(c)] else if (analysis.kind == "neko") [{program: "neko", args: [analysis.out]}] else if (analysis.kind == "js") [Js.test(analysis.out)] else [{program: program, args: []}];

		return {
			dir: dir,
			runDir: runDir,
			reportDirName: cfg.reportDir,
			reportDir: reportDir,
			workDir: workDir,
			workRoot: workRoot,
			settingsPath: settingsPath,
			manifestPath: manifestPath,
			typeCheck: {program: "haxe", args: kept ? haxeArgs([], copy) : haxeArgs(["--no-output"], cfg.hxml)},
			test: test,
			buildHxml: kept ? {path: copy, text: analysis.build} : null,
			cppDir: cppDir,
			program: program,
			env: cfg.env,
			lib: lib,
			inputs: inputsOf(cfg.hxml, lines, runDir),
			output: output,
			libs: libsOf(lines),
			keepable: !kept || output != null
		};
	}

	/** The libraries the hxml names, each once, in order. **/
	static function libsOf(lines:Array<Hxml.HxmlLine>):Array<String> {
		var libs:Array<String> = [];
		for (l in lines)
			if ((l.option == "-lib" || l.option == "--library" || l.option == "-L") && l.value != "" && libs.indexOf(l.value) < 0)
				libs.push(l.value);
		return libs;
	}

	/** The hxml files the build read and the files it names with `-resource`, absolute. **/
	static function inputsOf(hxml:String, lines:Array<Hxml.HxmlLine>, runDir:String):Array<String> {
		function abs(p:String):String
			return Paths.normalize(Path.isAbsolute(p) ? p : Path.normalize(runDir + "/" + p));
		var found = [abs(hxml)];
		for (l in lines) {
			var f = abs(l.file);
			if (found.indexOf(f) < 0)
				found.push(f);
			if (l.option == "-resource" || l.option == "--resource") {
				var at = l.value.lastIndexOf("@");
				var r = abs(at > 0 ? l.value.substr(0, at) : l.value);
				if (found.indexOf(r) < 0)
					found.push(r);
			}
		}
		return found;
	}

	/** What `page` needs of the hxml: a `-js` file inside the page's folder (all hxmutate serves), and no `--cmd` line, as the browser runs the tests. **/
	static function checkPage(hxml:String, analysis:Analysis, runDir:String, page:String):Void {
		var field = Config.FILE + ': field "page" (${page})';
		if (analysis.kind != "js")
			throw new Failure('$field is for a -js build, and $hxml has ${analysis.kind == null ? "no -js line" : "a -" + analysis.kind + " line instead"}');
		if (analysis.cmds.length > 0)
			throw new Failure('$field opens the page in a browser, and $hxml has --cmd lines, which a browser run doesn\'t use: take them out');
		var folder = Paths.normalize(Path.directory(Path.normalize(runDir + "/" + page)));
		var js = Paths.normalize(Path.isAbsolute(analysis.out) ? analysis.out : Path.normalize(runDir + "/" + analysis.out));
		var windows = Sys.systemName() == "Windows";
		var inside = (windows ? js.toLowerCase() : js).indexOf((windows ? folder.toLowerCase() : folder) + "/") == 0;
		if (!inside)
			throw new Failure('$field: the -js file ${analysis.out} of $hxml is outside the page\'s folder, which is all hxmutate serves: put the page and the file in one folder');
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

	/** The page the plan's tests open in a browser, or null when they run a program. **/
	public static function page(plan:PlanData):Null<Page> {
		for (c in plan.test)
			if (c.page != null)
				return c.page;
		return null;
	}

	/**
		One test run: starts the plan's commands in order, giving them `timeout` seconds in all. Stops at the first that fails or times out.
		`env` is the run's own environment variables (a mutant's id, its worker, its files), and `clock` the limit for each of its tests: see `Exec.run`.
	**/
	public static function runTests(plan:PlanData, ?timeout:Float, ?env:Map<String, String>, ?clock:TestClock):ExecResult {
		var total:ExecResult = {code: 0, timedOut: false, stdout: "", stderr: "", seconds: 0};
		env = Setup.environment(plan.env, env);
		for (c in plan.test) {
			var left = timeout == null ? null : Math.max(0.001, timeout - total.seconds);
			var r = c.page != null ? BrowserRun.run(c.page, left, env, clock) : Exec.run(c.program, c.args, left, c.cwd, env, null, clock);
			total = {code: r.code, timedOut: r.timedOut, stdout: total.stdout + r.stdout, stderr: total.stderr + r.stderr, seconds: total.seconds + r.seconds};
			if (r.code != 0)
				break;
		}
		return total;
	}
}
