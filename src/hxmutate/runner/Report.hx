package hxmutate.runner;

import haxe.Json;
import hxmutate.Version;

using StringTools;

typedef MutantLocation = {start:{line:Int, column:Int}, end:{line:Int, column:Int}}

typedef MutantResult = {
	id:String,
	file:String,
	mutatorName:String,
	replacement:String,
	location:MutantLocation,
	status:String,
	?statusReason:String,
	?duration:Float,
	/** With `perTest`: the tests that reach the mutant, by name. **/
	?coveredBy:Array<String>,
	/** With `perTest`, a Killed mutant: the test that failed. **/
	?killedBy:Array<String>,
	/** With `perTest`, a Killed mutant with no `killedBy`: the test the program ended in the middle of. For `Load`; the report has the `statusReason`. **/
	?endedIn:String,
	/** The function the mutant is in, when it is in one: kept in the report so `merge` can write `survivors.txt` from report files alone. **/
	?functionName:String,
	/** The `#if` conditions the mutant's file, function and own code are compiled under, for `survivors.txt` (a survivor only). **/
	?onlyWhen:Conditions.OnlyWhen
}

typedef Counts = {
	total:Int,
	killed:Int,
	timeout:Int,
	survived:Int,
	compileErrors:Int,
	/** Not run: no test reached them. **/
	?noCoverage:Int,
	/** Not run, and left out of the scores as `CompileError` is: `ignoreStatic`, `ignore`. **/
	?ignored:Int
}

/** The report, in the mutation-testing-report-schema format (version 2), and the summary. **/
class Report {
	/** The mutation-testing-elements bundle mutation.html loads (thread cfa2cbf6e8b0). **/
	public static inline var ELEMENTS_URL = "https://www.unpkg.com/mutation-testing-elements@3.9.0/dist/mutation-test-elements.js";

	public static function counts(results:Array<MutantResult>):Counts {
		var c:Counts = {total: results.length, killed: 0, timeout: 0, survived: 0, compileErrors: 0, noCoverage: 0, ignored: 0};
		for (r in results)
			switch r.status {
				case "Killed": c.killed++;
				case "Timeout": c.timeout++;
				case "Survived": c.survived++;
				case "CompileError": c.compileErrors++;
				case "NoCoverage": c.noCoverage++;
				case "Ignored": c.ignored++;
				default:
			}
		return c;
	}

	/** Killed and Timeout out of all but CompileError, as a percentage; null with none to count. **/
	public static function score(c:Counts):Null<Float> {
		var valid = c.total - c.compileErrors - ignored(c);
		return valid == 0 ? null : (c.killed + c.timeout) * 100 / valid;
	}

	/** Killed and Timeout out of the mutants that were reached: all but CompileError and NoCoverage; null with none. **/
	public static function scoreOfCovered(c:Counts):Null<Float> {
		var reached = c.total - c.compileErrors - ignored(c) - noCoverage(c);
		return reached == 0 ? null : (c.killed + c.timeout) * 100 / reached;
	}

	static inline function ignored(c:Counts):Int {
		return c.ignored == null ? 0 : c.ignored;
	}

	static inline function noCoverage(c:Counts):Int {
		return c.noCoverage == null ? 0 : c.noCoverage;
	}

	public static function formatScore(s:Null<Float>):String {
		if (s == null)
			return "n/a";
		var tenths = Math.round(s * 10);
		return '${Std.int(tenths / 10)}.${tenths % 10}%';
	}

	/** The seconds the runs that ended `Timeout` took, added up. **/
	public static function timeoutSeconds(results:Array<MutantResult>):Float {
		var ms = 0.0;
		for (r in results)
			if (r.status == "Timeout" && r.duration != null)
				ms += r.duration;
		return ms / 1000;
	}

	/** `26 s`, `9 min 20 s`, `1 h 5 min`: whole seconds, with the units that are not 0. **/
	public static function duration(seconds:Float):String {
		var s = Math.round(seconds);
		if (s < 60)
			return s + " s";
		if (s < 3600)
			return Std.int(s / 60) + " min" + (s % 60 == 0 ? "" : " " + (s % 60) + " s");
		var m = Std.int((s % 3600) / 60);
		return Std.int(s / 3600) + " h" + (m == 0 ? "" : " " + m + " min");
	}

	/** With `covered` (coverage analysis on) the summary also gives the count of mutants no test reached and the score of those that were. **/
	public static function summary(c:Counts, htmlPath:String, covered = false, ?timeoutSeconds:Float):Array<String> {
		inline function n(count:Int, one:String, many:String)
			return '$count ${count == 1 ? one : many}';
		var none = covered ? ', ${noCoverage(c)} no coverage' : "";
		var skipped = ignored(c) > 0 ? ', ${ignored(c)} ignored' : "";
		var ofCovered = covered ? ' (${formatScore(scoreOfCovered(c))} of covered)' : "";
		var took = c.timeout > 0 && timeoutSeconds != null && timeoutSeconds > 0 ? ' (timeouts took ${duration(timeoutSeconds)})' : "";
		return [
			'hxmutate: ${n(c.total, "mutant", "mutants")}, ${c.killed} killed, ${c.timeout} timeout, ${c.survived} survived$none$skipped, ${n(c.compileErrors, "compile error", "compile errors")}$took',
			'mutation score: ${formatScore(score(c))}$ofCovered',
			'report: $htmlPath'
		];
	}

	/** The report object. `sources` maps each file to its text; `testFiles` (with `perTest`) is the report's `testFiles`. **/
	public static function build(projectRoot:String, results:Array<MutantResult>, sources:Map<String, String>, ?testFiles:Dynamic):Dynamic {
		var files:Dynamic = {};
		var order:Array<String> = [];
		var byFile = new Map<String, Array<Dynamic>>();
		for (r in results) {
			if (!byFile.exists(r.file)) {
				byFile.set(r.file, []);
				order.push(r.file);
			}
			var m:Dynamic = {
				id: r.id,
				mutatorName: r.mutatorName,
				replacement: r.replacement,
				location: r.location,
				status: r.status
			};
			if (r.statusReason != null)
				m.statusReason = r.statusReason;
			if (r.duration != null)
				m.duration = Math.round(r.duration);
			if (r.coveredBy != null)
				m.coveredBy = r.coveredBy;
			if (r.killedBy != null)
				m.killedBy = r.killedBy;
			if (r.functionName != null)
				m.functionName = r.functionName;
			if (r.onlyWhen != null)
				m.onlyWhen = r.onlyWhen;
			byFile.get(r.file).push(m);
		}
		for (f in order)
			Reflect.setField(files, f, {
				language: "haxe",
				source: sources.exists(f) ? sources.get(f) : "",
				mutants: byFile.get(f)
			});
		var report:Dynamic = {
			schemaVersion: "2",
			framework: {name: "hxmutate", version: Version.VERSION},
			thresholds: {high: 80, low: 60},
			projectRoot: projectRoot,
			files: files
		};
		if (testFiles != null)
			report.testFiles = testFiles;
		return report;
	}

	public static function json(report:Dynamic):String {
		return valid(Json.stringify(report, null, "  "));
	}

	/** `json` with the control characters that `Json` leaves as they are in a string (such as the one in `split("\x1f")`) escaped: JSON doesn't allow them, and a page or a tool can't read a report that has one. **/
	static function valid(json:String):String
		return ~/[\x00-\x09\x0B-\x1F]/g.map(json, r -> "\\u" + r.matched(0).charCodeAt(0).hex(4));

	/** A page that shows the report with mutation-testing-elements, opened from disk. **/
	public static function html(report:Dynamic):String {
		// Inside a <script>, "</" would end it; "<\/" is the same JSON.
		var data = valid(Json.stringify(report)).replace("</", "<\\/").replace("<!--", "<\\!--");
		return '<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>hxmutate report</title>
<script src="$ELEMENTS_URL"></script>
</head>
<body>
<mutation-test-report-app title-postfix="hxmutate"></mutation-test-report-app>
<script>
document.querySelector("mutation-test-report-app").report = $data;
</script>
</body>
</html>
';
	}
}
