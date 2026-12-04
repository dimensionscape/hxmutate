package hxmutate;

import haxe.Json;
import haxe.io.Path;
import hxmutate.Config.Settings;
import hxmutate.Report.MutantResult;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** One run of hxmutate over a project: check, baseline, each mutant, report. **/
class Runner {
	/**
		Runs hxmutate in `projectDir`, with hxmutate's own sources in `libDir/src`.
		Returns the exit status: 0 done, 1 below `thresholds.break`, 2 couldn't run.
	**/
	public static function run(projectDir:String, libDir:String, ?print:String->Void, ?printError:String->Void):Int {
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
			Sys.putEnv("HXMUTATE_ACTIVE", "");
			printError("hxmutate: error: " + f.message);
			return 2;
		}
	}

	static function runIn(projectDir:String, libDir:String, print:String->Void, printError:String->Void):Int {
		if (!FileSystem.exists(projectDir) || !FileSystem.isDirectory(projectDir))
			throw new Failure('no folder at $projectDir');
		var dir = Paths.normalize(FileSystem.fullPath(projectDir));
		var cfg = Config.load(dir);
		Sys.setCwd(dir);

		var reportDir = Path.isAbsolute(cfg.reportDir) ? cfg.reportDir : dir + "/" + cfg.reportDir;
		var work = reportDir + "/.hxmutate";
		try {
			mkdirs(work);
		} catch (e:Dynamic) {
			throw new Failure('can\'t create $reportDir: $e');
		}
		var settingsPath = work + "/settings.json";
		var manifestPath = work + "/mutants.json";
		var lib = Paths.normalize(FileSystem.fullPath(libDir)) + "/src";

		function haxeArgs(extra:Array<String>):Array<String> {
			return ["-cp", lib, "-D", "hxmutate_settings=" + settingsPath, "--macro", "hxmutate.Mutator.apply()"].concat(extra).concat([cfg.hxml]);
		}

		// Type-check every mutant at once; leave out those the compiler names, until it types.
		var exclude:Array<String> = [];
		var reasons = new Map<String, String>();
		Sys.putEnv("HXMUTATE_ACTIVE", "");
		while (true) {
			File.saveContent(settingsPath, Json.stringify({
				root: dir,
				mutate: cfg.mutate,
				manifest: manifestPath,
				exclude: exclude
			}));
			if (FileSystem.exists(manifestPath))
				FileSystem.deleteFile(manifestPath);
			var check = Exec.run("haxe", haxeArgs(["--no-output"]));
			if (check.code == 0)
				break;
			var output = (check.stderr + "\n" + check.stdout).trim();
			var found = CompilerErrors.inMutants(output);
			var fresh = [for (k in found.keys()) if (exclude.indexOf(k) < 0) k];
			if (fresh.length == 0)
				throw new Failure('the test build doesn\'t compile:\n$output');
			for (k in fresh) {
				exclude.push(k);
				reasons.set(k, found.get(k));
			}
		}
		if (!FileSystem.exists(manifestPath))
			throw new Failure('the test build wrote no list of mutants: is ${cfg.hxml} a Haxe build?');
		var mutants:Array<Dynamic> = Json.parse(File.getContent(manifestPath)).mutants;

		// The baseline: the tests must pass with no mutant active.
		var baseline = Exec.run("haxe", haxeArgs([]));
		if (baseline.code != 0)
			throw new Failure('the tests fail with no mutant active; they must pass before mutation testing.\n' + tail(baseline.stdout + "\n" + baseline.stderr));
		var timeout = baseline.seconds * cfg.timeoutFactor + cfg.timeoutMS / 1000;

		var results:Array<MutantResult> = [];
		var n = mutants.length;
		for (m in mutants) {
			var r:MutantResult = {
				id: m.id,
				file: m.file,
				mutatorName: m.mutatorName,
				replacement: m.replacement,
				location: m.location,
				status: ""
			};
			if (m.excluded) {
				r.status = "CompileError";
				var reason = reasons.get(m.key);
				if (reason != null)
					r.statusReason = reason;
			} else {
				Sys.putEnv("HXMUTATE_ACTIVE", Std.string(m.id));
				var run = Exec.run("haxe", haxeArgs([]), timeout);
				r.duration = run.seconds * 1000;
				r.status = run.timedOut ? "Timeout" : (run.code == 0 ? "Survived" : "Killed");
			}
			results.push(r);
			print('[${m.id}/$n] ${r.status} ${m.mutatorName} ${m.file}:${m.location.start.line} ${m.replacement}');
		}
		Sys.putEnv("HXMUTATE_ACTIVE", "");

		var sources = new Map<String, String>();
		for (r in results)
			if (!sources.exists(r.file))
				sources.set(r.file, try File.getContent(dir + "/" + r.file) catch (_:Dynamic) "");
		var report = Report.build(dir, results, sources);
		File.saveContent(reportDir + "/mutation.json", Report.json(report));
		File.saveContent(reportDir + "/mutation.html", Report.html(report));
		removeDir(work);

		var counts = Report.counts(results);
		for (line in Report.summary(counts, cfg.reportDir + "/mutation.html"))
			print(line);

		var score = Report.score(counts);
		if (cfg.breakAt != null && score != null && score < cfg.breakAt) {
			printError('hxmutate: mutation score ${Report.formatScore(score)} is below thresholds.break, ${cfg.breakAt}');
			return 1;
		}
		return 0;
	}

	static function tail(text:String, lines = 30):String {
		var all = text.trim().split("\n");
		return all.slice(Std.int(Math.max(0, all.length - lines))).join("\n");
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
