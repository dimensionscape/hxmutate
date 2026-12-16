package hxmutate.runner;

import hxmutate.Manifest.ManifestEntry;
import hxmutate.runner.CoverageFile.CoverageData;
import hxmutate.runner.Report.MutantResult;
import sys.io.File;

using StringTools;

/**
	`survivors.txt` (`reading.md`, "The survivors list"): the mutants to look at, `Survived` and
	`NoCoverage`, under a line for each file and each function. A `Survived` line ends with the
	test classes that reach the mutant, when the coverage has per-test data.
**/
/** What one build of several saw: its mutants and what its baseline reached, for the test classes of a survivor (`builds.md`). **/
typedef SurvivorBuild = {
	name:Null<String>,
	mutants:Array<ManifestEntry>,
	coverage:Null<CoverageData>
}

class Survivors {
	public static function write(path:String, results:Array<MutantResult>, mutants:Array<ManifestEntry>, sources:Map<String, String>,
			?coverage:CoverageData, ?builds:Array<SurvivorBuild>):Void {
		File.saveContent(path, text(results, mutants, sources, coverage, builds));
	}

	/** The file's text: one line per mutant, a line for each file and function, and the count. **/
	public static function text(results:Array<MutantResult>, mutants:Array<ManifestEntry>, sources:Map<String, String>,
			coverage:Null<CoverageData>, ?builds:Array<SurvivorBuild>):String {
		var perBuild:Null<Array<Map<String, ManifestEntry>>> = null;
		if (builds != null)
			perBuild = [for (b in builds) [for (m in b.mutants) m.id => m]];
		var entries = new Map<String, ManifestEntry>();
		for (m in mutants)
			entries.set(m.id, m);
		var texts = new Map<String, Array<String>>();
		var lines:Array<String> = [];
		var files:Array<String> = [];
		var shown = 0;
		var file:Null<String> = null;
		var fn:Null<String> = null;
		var fileKey:Null<String> = null, fnKey:Null<String> = null;
		for (r in results) {
			if (r.status != "Survived" && r.status != "NoCoverage")
				continue;
			var m = entries.get(r.id);
			var name = r.functionName != null ? r.functionName : m == null || m.fn == null ? "(function not named)" : m.fn.name;
			var w = r.onlyWhen;
			var fileOnly = w == null ? null : w.file, fnOnly = w == null ? null : w.fn;
			if (r.file + "|" + fileOnly != fileKey) {
				file = r.file;
				fileKey = r.file + "|" + fileOnly;
				fn = null;
				fnKey = null;
				lines.push(file + only(fileOnly));
				if (files.indexOf(file) < 0)
					files.push(file);
			}
			if (name + "|" + fnOnly != fnKey) {
				fn = name;
				fnKey = name + "|" + fnOnly;
				lines.push("  " + name + only(fnOnly));
			}
			if (!texts.exists(file))
				texts.set(file, (sources.exists(file) ? sources.get(file) : "").replace("\r", "").split("\n"));
			lines.push("    " + row(r, texts.get(file), m, coverage, builds, perBuild) + only(w == null ? null : w.mutant));
			shown++;
		}
		if (shown == 0)
			return "0 mutants to look at\n";
		lines.push('$shown ${shown == 1 ? "mutant" : "mutants"} to look at in ${files.length} ${files.length == 1 ? "file" : "files"}');
		return lines.join("\n") + "\n";
	}

	/** ` (only when !flash)` after a line, or nothing. **/
	static function only(condition:Null<String>):String
		return condition == null ? "" : ' (only when $condition)';

	/** `Survived   ID LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT`, and the test classes for a `Survived` one. **/
	static function row(r:MutantResult, source:Array<String>, m:Null<ManifestEntry>, coverage:Null<CoverageData>, builds:Null<Array<SurvivorBuild>>,
			perBuild:Null<Array<Map<String, ManifestEntry>>>):String {
		var text = r.status.rpad(" ", 10) + ' ${r.id} ${r.location.start.line}:${r.location.start.column} ${r.mutatorName} '
			+ '${Runner.shown(source, r.location, m == null ? null : m.original)} -> ${Runner.spaced(r.replacement)}';
		var tests:Array<String> = [];
		if (r.status == "Survived" && builds != null) {
			// Several builds: each one's classes, with its name when there are several.
			for (i in 0...builds.length) {
				var e = perBuild[i].get(r.id);
				if (e != null)
					for (c in testClasses(builds[i].coverage, e.index))
						tests.push(Builds.named(builds[i].name, c));
			}
		} else if (r.status == "Survived" && m != null)
			tests = testClasses(coverage, m.index);
		else if (r.status == "Survived" && r.coveredBy != null) {
			// From report files alone (`merge`): the classes of the tests the report says reach the mutant, as in the report (`build:` kept).
			for (t in r.coveredBy) {
				var dot = t.lastIndexOf(".");
				var cls = dot < 0 ? t : t.substr(0, dot);
				if (tests.indexOf(cls) < 0)
					tests.push(cls);
			}
			tests.sort((a, b) -> Reflect.compare(a, b));
		}
		return tests.length == 0 ? text : text + "   tests: " + tests.join(", ");
	}

	/** The classes (`package.Class`: the test's name without its method) of the tests that marked build index `index`, sorted, each once. **/
	static function testClasses(coverage:Null<CoverageData>, index:Int):Array<String> {
		var classes:Array<String> = [];
		if (coverage == null)
			return classes;
		for (t in coverage.tests) {
			if (t.marks.indexOf(index) < 0)
				continue;
			var dot = t.name.lastIndexOf(".");
			var cls = dot < 0 ? t.name : t.name.substr(0, dot);
			if (classes.indexOf(cls) < 0)
				classes.push(cls);
		}
		classes.sort((a, b) -> Reflect.compare(a, b));
		return classes;
	}
}
