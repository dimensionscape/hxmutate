package hxmutate.runner;

import haxe.Json;
import haxe.io.Path;
import hxmutate.Failure;
import hxmutate.Paths;
import hxmutate.runner.Report.MutantResult;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** A report file, read: its name as the user gave it, and what it holds. **/
typedef ReportFile = {name:String, data:Dynamic}

/**
	`haxelib run hxmutate merge FILE... --out DIR` (`incremental.md`, "Merging reports"): the reports hxmutate
	wrote, such as the parts of a run in parts, as one `mutation.json` and `mutation.html` in `DIR`, with the
	summary of the merged report and `thresholds.break` of `hxmutate.json` in the current folder checked against it.
**/
class Merge {
	/** What `merge` was asked: the report files, the folder for the merged report, or what is wrong with the command line. **/
	public static function parse(args:Array<String>):{files:Array<String>, out:Null<String>, ?error:String} {
		var files:Array<String> = [], out:Null<String> = null;
		var i = 0;
		while (i < args.length) {
			var a = args[i];
			if (a == "--out") {
				var dir = i + 1 < args.length ? args[i + 1] : "";
				if (dir == "" || dir.startsWith("--"))
					return {files: files, out: out, error: "--out needs a folder for the merged report, such as reports"};
				out = dir;
				i++;
			} else if (a.startsWith("-") && a.length > 1) {
				return {files: files, out: out, error: 'unknown option $a for merge'};
			} else {
				files.push(a);
			}
			i++;
		}
		if (files.length == 0)
			return {files: files, out: out, error: "merge needs report files: haxelib run hxmutate merge FILE... --out DIR"};
		if (out == null)
			return {files: files, out: out, error: "merge needs --out DIR, the folder for the merged report"};
		return {files: files, out: out};
	}

	/**
		Merges the report files `args` names (relative to `projectDir`) into the folder after `--out`. Returns the exit status:
		0 merged, 1 below `thresholds.break`, 2 couldn't merge (and nothing is written).
	**/
	public static function run(projectDir:String, args:Array<String>, ?print:String->Void, ?printError:String->Void):Int {
		if (print == null)
			print = s -> {
				Sys.println(s);
				Sys.stdout().flush();
			};
		if (printError == null)
			printError = s -> Sys.stderr().writeString(s + "\n");
		try {
			return merge(projectDir, args, print, printError);
		} catch (f:Failure) {
			printError("hxmutate: error: " + f.message);
			return 2;
		}
	}

	static function merge(projectDir:String, args:Array<String>, print:String->Void, printError:String->Void):Int {
		var asked = parse(args);
		if (asked.error != null)
			throw new Failure(asked.error);
		var here = Paths.normalize(projectDir);
		function resolve(p:String):String
			return Path.isAbsolute(p) ? Paths.normalize(p) : Paths.normalize(here + "/" + p);
		var reports:Array<ReportFile> = [for (f in asked.files) {name: f, data: read(resolve(f), f)}];
		// Before anything is written: a bad `hxmutate.json` is an error too.
		var breakAt = thresholdBreak(here);

		var merged = combine(reports);
		var out = resolve(asked.out);
		try {
			if (!FileSystem.exists(out))
				FileSystem.createDirectory(out);
			File.saveContent(out + "/mutation.json", Report.json(merged.report));
			File.saveContent(out + "/mutation.html", Report.html(merged.report));
			var sources = new Map<String, String>();
			for (f in Reflect.fields(merged.report.files))
				sources.set(f, Reflect.field(Reflect.field(merged.report.files, f), "source"));
			Survivors.write(out + "/survivors.txt", merged.results, [], sources);
		} catch (e:Dynamic) {
			throw new Failure('can\'t write the merged report in ${asked.out}: $e');
		}

		var results = merged.results;
		var counts = Report.counts(results);
		var covered = counts.noCoverage > 0 || Lambda.exists(results, r -> r.coveredBy != null);
		for (line in Report.summary(counts, Paths.normalize(asked.out) + "/mutation.html", covered, Report.timeoutSeconds(results)))
			print(line);
		var score = Report.score(counts);
		if (breakAt != null && score != null && score < breakAt) {
			printError('hxmutate: mutation score ${Report.formatScore(score)} is below thresholds.break, $breakAt');
			return 1;
		}
		return 0;
	}

	static function read(path:String, name:String):Dynamic {
		if (!FileSystem.exists(path) || FileSystem.isDirectory(path))
			throw new Failure('$name: no report file there');
		var text = try File.getContent(path) catch (e:Dynamic) throw new Failure('$name: can\'t be read: $e');
		var data:Dynamic = try Json.parse(text) catch (e:Dynamic) throw new Failure('$name: is not a report: not JSON');
		if (data == null || data.files == null || !Reflect.isObject(data.files) || (data.files is String) || (data.files is Array))
			throw new Failure('$name: is not a report written by hxmutate: it has no "files"');
		return data;
	}

	/** `thresholds.break` of `hxmutate.json` in `dir`, or null when there is none (no file, or no such field). **/
	static function thresholdBreak(dir:String):Null<Float> {
		var path = dir + "/" + Config.FILE;
		if (!FileSystem.exists(path))
			return null;
		var data:Dynamic = try Json.parse(File.getContent(path)) catch (e:Dynamic) throw new Failure('${Config.FILE}: can\'t be read: not JSON');
		var t:Dynamic = data == null ? null : Reflect.field(data, "thresholds");
		if (t == null || !Reflect.isObject(t) || (t is String) || (t is Array))
			return null;
		var b:Dynamic = Reflect.field(t, "break");
		if (b == null)
			return null;
		if (!(b is Float) && !(b is Int))
			throw new Failure('${Config.FILE}: field "thresholds.break" must be a number from 0 to 100');
		var f:Float = b;
		if (Math.isNaN(f) || f < 0 || f > 100)
			throw new Failure('${Config.FILE}: field "thresholds.break" must be a number from 0 to 100');
		return f;
	}

	/**
		The reports as one: every mutant once, in the order of a report (file, then position, then id for mutants at one place), with the best
		status any report gave it (`Builds.rank`; the first report's wins a tie) and the `coveredBy` and
		`killedBy` of all of them. Reports whose sources differ for one file name are a Failure that names the file.
	**/
	public static function combine(reports:Array<ReportFile>):{report:Dynamic, results:Array<MutantResult>} {
		var sources = new Map<String, String>(), from = new Map<String, String>();
		var testFiles = new Map<String, Array<{id:String, name:String}>>();
		var testOrder:Array<String> = [];
		var byId = new Map<String, MutantResult>();
		var order:Array<MutantResult> = [];
		var projectRoot = "";
		for (r in reports) {
			if (projectRoot == "" && Std.isOfType(r.data.projectRoot, String))
				projectRoot = r.data.projectRoot;
			for (file in Reflect.fields(r.data.files)) {
				var entry:Dynamic = Reflect.field(r.data.files, file);
				var source:String = entry != null && Std.isOfType(entry.source, String) ? entry.source : "";
				if (sources.exists(file)) {
					if (sources.get(file) != source)
						throw new Failure('$file is not the same source in ${from.get(file)} and ${r.name}: the reports are of different code');
				} else {
					sources.set(file, source);
					from.set(file, r.name);
				}
				var mutants:Array<Dynamic> = entry != null && entry.mutants != null ? entry.mutants : [];
				for (m in mutants) {
					var id:String = m.id;
					var had = byId.get(id);
					if (had == null) {
						var copy:MutantResult = {
							id: id,
							file: file,
							mutatorName: m.mutatorName,
							replacement: m.replacement,
							location: m.location,
							status: m.status
						};
						if (m.statusReason != null)
							copy.statusReason = m.statusReason;
						if (m.duration != null)
							copy.duration = m.duration;
						if (m.coveredBy != null)
							copy.coveredBy = (m.coveredBy : Array<String>).copy();
						if (m.killedBy != null)
							copy.killedBy = (m.killedBy : Array<String>).copy();
						if (Std.isOfType(m.functionName, String))
							copy.functionName = m.functionName;
						if (m.onlyWhen != null && Reflect.isObject(m.onlyWhen))
							{
							var w:Conditions.OnlyWhen = {};
							if (Std.isOfType(m.onlyWhen.file, String))
								w.file = m.onlyWhen.file;
							if (Std.isOfType(m.onlyWhen.fn, String))
								w.fn = m.onlyWhen.fn;
							if (Std.isOfType(m.onlyWhen.mutant, String))
								w.mutant = m.onlyWhen.mutant;
							copy.onlyWhen = w;
						}
						byId.set(id, copy);
						order.push(copy);
						continue;
					}
					if (Builds.rank(m.status) < Builds.rank(had.status)) {
						had.status = m.status;
						had.statusReason = m.statusReason;
						had.duration = m.duration;
					}
					if (m.coveredBy != null)
						had.coveredBy = union(had.coveredBy, m.coveredBy);
					if (m.killedBy != null)
						had.killedBy = union(had.killedBy, m.killedBy);
					if (had.functionName == null && Std.isOfType(m.functionName, String))
						had.functionName = m.functionName;
				}
			}
			if (r.data.testFiles != null)
				for (file in Reflect.fields(r.data.testFiles)) {
					if (!testFiles.exists(file)) {
						testFiles.set(file, []);
						testOrder.push(file);
					}
					var known = testFiles.get(file);
					var tests:Array<Dynamic> = Reflect.field(Reflect.field(r.data.testFiles, file), "tests");
					if (tests != null)
						for (t in tests)
							if (!Lambda.exists(known, k -> k.id == t.id))
								known.push({id: t.id, name: t.name});
				}
		}
		var results = order.copy();
		results.sort((a, b) -> {
			if (a.file != b.file)
				return a.file < b.file ? -1 : 1;
			var x = a.location.start, y = b.location.start;
			if (x.line != y.line)
				return x.line - y.line;
			if (x.column != y.column)
				return x.column - y.column;
			var p = a.location.end, q = b.location.end;
			if (p.line != q.line)
				return p.line - q.line;
			if (p.column != q.column)
				return p.column - q.column;
			return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
		});
		var tf:Dynamic = null;
		if (testOrder.length > 0) {
			tf = {};
			testOrder.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
			for (file in testOrder)
				Reflect.setField(tf, file, {tests: testFiles.get(file)});
		}
		return {report: Report.build(projectRoot, results, sources, tf), results: results};
	}

	/** `a` and then what `b` has that `a` hasn't, in order; `a` may be null. **/
	static function union(a:Null<Array<String>>, b:Array<String>):Array<String> {
		var out = a == null ? [] : a;
		for (t in b)
			if (out.indexOf(t) < 0)
				out.push(t);
		return out;
	}
}
