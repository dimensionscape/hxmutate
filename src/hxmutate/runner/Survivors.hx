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
class Survivors {
	public static function write(path:String, results:Array<MutantResult>, mutants:Array<ManifestEntry>, sources:Map<String, String>,
			?coverage:CoverageData):Void {
		File.saveContent(path, text(results, mutants, sources, coverage));
	}

	/** The file's text: one line per mutant, a line for each file and function, and the count. **/
	public static function text(results:Array<MutantResult>, mutants:Array<ManifestEntry>, sources:Map<String, String>,
			coverage:Null<CoverageData>):String {
		var entries = new Map<String, ManifestEntry>();
		for (m in mutants)
			entries.set(m.id, m);
		var texts = new Map<String, Array<String>>();
		var lines:Array<String> = [];
		var files:Array<String> = [];
		var shown = 0;
		var file:Null<String> = null;
		var fn:Null<String> = null;
		for (r in results) {
			if (r.status != "Survived" && r.status != "NoCoverage")
				continue;
			var m = entries.get(r.id);
			var name = m == null || m.fn == null ? "(function not named)" : m.fn.name;
			if (r.file != file) {
				file = r.file;
				fn = null;
				lines.push(file);
				if (files.indexOf(file) < 0)
					files.push(file);
			}
			if (name != fn) {
				fn = name;
				lines.push("  " + name);
			}
			if (!texts.exists(file))
				texts.set(file, (sources.exists(file) ? sources.get(file) : "").replace("\r", "").split("\n"));
			lines.push("    " + row(r, texts.get(file), m, coverage));
			shown++;
		}
		if (shown == 0)
			return "0 mutants to look at\n";
		lines.push('$shown ${shown == 1 ? "mutant" : "mutants"} to look at in ${files.length} ${files.length == 1 ? "file" : "files"}');
		return lines.join("\n") + "\n";
	}

	/** `Survived   ID LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT`, and the test classes for a `Survived` one. **/
	static function row(r:MutantResult, source:Array<String>, m:Null<ManifestEntry>, coverage:Null<CoverageData>):String {
		var text = r.status.rpad(" ", 10) + ' ${r.id} ${r.location.start.line}:${r.location.start.column} ${r.mutatorName} '
			+ '${Runner.code(source, r.location)} -> ${Runner.spaced(r.replacement)}';
		var tests = r.status == "Survived" && m != null ? testClasses(coverage, m.index) : [];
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
