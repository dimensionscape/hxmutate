package merge;

import haxe.Json;
import hxmutate.runner.Cli;
import hxmutate.runner.Merge;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** `merge FILE... --out DIR` (incremental.md, "Merging reports"). **/
class TestMerge extends FixtureTest {
	static inline var PROJECT = "fixtures/merge/project";
	static inline var WORK = "fixtures/merge/out";
	static final statuses = ["Killed", "Timeout", "Survived", "NoCoverage", "Ignored", "CompileError"];

	function setup() {
		clean();
		FileSystem.createDirectory(WORK);
	}

	function teardown() {
		clean();
	}

	static function clean():Void {
		for (d in [WORK, PROJECT + "/reports"])
			if (FileSystem.exists(d))
				removeAll(d);
	}

	static function removeAll(path:String):Void {
		if (!FileSystem.isDirectory(path)) {
			FileSystem.deleteFile(path);
			return;
		}
		for (f in FileSystem.readDirectory(path))
			removeAll(path + "/" + f);
		FileSystem.deleteDirectory(path);
	}

	// --- reports made by hand

	function mutant(id:String, line:Int, status:String, ?extra:Dynamic):Dynamic {
		var m:Dynamic = {
			id: id,
			mutatorName: "EqualityOperator",
			replacement: "a != b",
			location: {start: {line: line, column: 3}, end: {line: line, column: 9}},
			status: status
		};
		if (extra != null)
			for (f in Reflect.fields(extra))
				Reflect.setField(m, f, Reflect.field(extra, f));
		return m;
	}

	/** `files`: file name => {source, mutants}. **/
	function rep(files:Dynamic, ?testFiles:Dynamic):Dynamic {
		var r:Dynamic = {
			schemaVersion: "2",
			framework: {name: "hxmutate", version: "0.0.0"},
			thresholds: {high: 80, low: 60},
			projectRoot: "C:/ci/project",
			files: files
		};
		if (testFiles != null)
			r.testFiles = testFiles;
		return r;
	}

	function one(file:String, source:String, mutants:Array<Dynamic>):Dynamic {
		var files:Dynamic = {};
		Reflect.setField(files, file, {language: "haxe", source: source, mutants: mutants});
		return rep(files);
	}

	function write(name:String, data:Dynamic):Void {
		File.saveContent(WORK + "/" + name, Json.stringify(data));
	}

	/** `merge` as the command line gives it, in the folder `from`; `names` are in `fixtures/merge/out`. **/
	function merge(from:String, names:Array<String>, ?outDir = "merged"):Int {
		out = [];
		err = [];
		var rel = from == WORK ? "" : "../out/";
		var out2 = from == WORK ? outDir : "../out/" + outDir;
		return Merge.run(from, [for (n in names) rel + n].concat(["--out", out2]), s -> out.push(s), s -> err.push(s));
	}

	function merged():Dynamic {
		return Json.parse(File.getContent(WORK + "/merged/mutation.json"));
	}

	function mutantsOf(r:Dynamic, file:String):Array<Dynamic> {
		return Reflect.field(r.files, file).mutants;
	}

	// --- statuses

	/** Of the statuses a mutant has in several files, the first of these wins, in any order of the files. **/
	function testTheFirstStatusWins() {
		for (i in 0...statuses.length)
			for (j in i + 1...statuses.length)
				for (flip in [false, true]) {
					var win = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, statuses[i])]);
					var lose = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, statuses[j])]);
					var m = Merge.combine(flip ? [{name: "w", data: win}, {name: "l", data: lose}] : [{name: "l", data: lose}, {name: "w", data: win}]);
					Assert.equals(1, m.results.length);
					Assert.equals(statuses[i], m.results[0].status, '${statuses[i]} and ${statuses[j]}');
				}
	}

	function testWinnerBringsItsReasonAndTime() {
		var neko = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Survived", {statusReason: "from neko", duration: 5})]);
		var cpp = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Killed", {statusReason: "from cpp", duration: 7})]);
		var m = Merge.combine([{name: "neko", data: neko}, {name: "cpp", data: cpp}]).results[0];
		Assert.equals("Killed", m.status);
		Assert.equals("from cpp", m.statusReason);
		Assert.equals(7.0, m.duration);
		// The same status in both: the first file's reason.
		var m = Merge.combine([{name: "a", data: neko}, {name: "b", data: neko}]).results[0];
		Assert.equals("from neko", m.statusReason);
	}

	function testTestsOfAllTheFiles() {
		var a = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Survived", {coveredBy: ["t1", "t2"]})]);
		var b = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Killed", {coveredBy: ["t2", "t3"], killedBy: ["t3"]})]);
		var c = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Killed", {killedBy: ["t1"]})]);
		var m = Merge.combine([{name: "a", data: a}, {name: "b", data: b}, {name: "c", data: c}]).results[0];
		Assert.same(["t1", "t2", "t3"], m.coveredBy);
		Assert.same(["t3", "t1"], m.killedBy);
		// None of them has the field: the merged mutant has none.
		var n = Merge.combine([{name: "a", data: one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Survived")])}]).results[0];
		Assert.isNull(n.coveredBy);
		Assert.isNull(n.killedBy);
	}

	// --- files

	function twoParts() {
		var srcA = "a1\na2\na3\n", srcB = "b1\nb2\n";
		var files1:Dynamic = {};
		Reflect.setField(files1, "src/B.hx", {language: "haxe", source: srcB, mutants: [mutant("bbbbbbbbbbb2", 2, "Survived")]});
		Reflect.setField(files1, "src/A.hx", {language: "haxe", source: srcA, mutants: [mutant("aaaaaaaaaaa3", 3, "Killed"), mutant("aaaaaaaaaaa1", 1, "Timeout")]});
		var files2:Dynamic = {};
		Reflect.setField(files2, "src/A.hx", {language: "haxe", source: srcA, mutants: [mutant("aaaaaaaaaaa2", 2, "NoCoverage")]});
		Reflect.setField(files2, "src/B.hx", {language: "haxe", source: srcB, mutants: [mutant("bbbbbbbbbbb1", 1, "CompileError")]});
		write("1of2.json", rep(files1));
		write("2of2.json", rep(files2));
	}

	function testPartsMakeOneReportInTheOrderOfAReport() {
		twoParts();
		Assert.equals(0, merge(WORK, ["1of2.json", "2of2.json"]));
		Assert.same([], err);
		var r = merged();
		Assert.same(["src/A.hx", "src/B.hx"], Reflect.fields(r.files));
		Assert.same(["aaaaaaaaaaa1", "aaaaaaaaaaa2", "aaaaaaaaaaa3"], [for (m in mutantsOf(r, "src/A.hx")) m.id]);
		Assert.same(["bbbbbbbbbbb1", "bbbbbbbbbbb2"], [for (m in mutantsOf(r, "src/B.hx")) m.id]);
		Assert.equals("a1\na2\na3\n", Reflect.field(r.files, "src/A.hx").source);
		Assert.equals("haxe", Reflect.field(r.files, "src/A.hx").language);
		Assert.equals("2", r.schemaVersion);
		Assert.equals("hxmutate", r.framework.name);
		Assert.equals("C:/ci/project", r.projectRoot);
		Assert.isTrue(FileSystem.exists(WORK + "/merged/mutation.html"));
		Assert.isTrue(File.getContent(WORK + "/merged/mutation.html").indexOf("aaaaaaaaaaa2") > 0);
		// The summary of the merged report: 5 mutants, 1 killed, 1 timeout, 1 survived, 1 no coverage, 1 compile error.
		Assert.isTrue(out[0].startsWith("hxmutate: 5 mutants, 1 killed, 1 timeout, 1 survived, 1 no coverage, 1 compile error"), out[0]);
		Assert.equals("mutation score: 50.0% (66.7% of covered)", out[1]);
		Assert.equals("report: merged/mutation.html", out[2]);
	}

	/** `survivors.txt` of the merged report: a line for each file and function, `Survived` with its test classes, `NoCoverage` without. **/
	function testSurvivorsOfTheMergedReport() {
		var src = "line1\n  return a == b;\n  return c != d;\nline4\n";
		var f1:Dynamic = {};
		Reflect.setField(f1, "src/A.hx", {language: "haxe", source: src, mutants: [
			mutant("aaaaaaaaaaa2", 3, "Survived", {functionName: "second", coveredBy: ["t.CTest.testA", "t.BTest.testB"]}),
			mutant("aaaaaaaaaaa1", 2, "Killed", {functionName: "first", coveredBy: ["t.ATest.testA"]})]});
		var f2:Dynamic = {};
		Reflect.setField(f2, "src/A.hx", {language: "haxe", source: src, mutants: [
			mutant("aaaaaaaaaaa2", 3, "Survived", {functionName: "second", coveredBy: ["t.BTest.testB2"]}),
			mutant("aaaaaaaaaaa3", 4, "NoCoverage", {functionName: "third", coveredBy: []}),
			mutant("aaaaaaaaaaa1", 2, "Survived", {functionName: "first", coveredBy: ["t.ATest.testA"]})]});
		write("1of2.json", rep(f1));
		write("2of2.json", rep(f2));
		merge(WORK, ["1of2.json", "2of2.json"]);
		var lines = File.getContent(WORK + "/merged/survivors.txt").split("\n");
		Assert.equals("src/A.hx", lines[0]);
		Assert.equals("  second", lines[1]);
		Assert.isTrue(lines[2].startsWith("    Survived   aaaaaaaaaaa2 3:3 EqualityOperator "), lines[2]);
		Assert.isTrue(lines[2].endsWith("   tests: t.BTest, t.CTest"), lines[2]);
		Assert.equals("  third", lines[3]);
		Assert.isTrue(lines[4].startsWith("    NoCoverage aaaaaaaaaaa3 4:3 "), lines[4]);
		Assert.isFalse(lines[4].indexOf("tests:") >= 0);
		Assert.equals("2 mutants to look at in 1 file", lines[5]);
		// A report with nothing to look at.
		write("ok.json", one("src/A.hx", src, [mutant("aaaaaaaaaaa1", 2, "Killed")]));
		merge(WORK, ["ok.json"], "ok");
		Assert.equals("0 mutants to look at\n", File.getContent(WORK + "/ok/survivors.txt"));
	}

	function testTheOrderOfTheFilesDoesNotMatter() {
		twoParts();
		Assert.equals(0, merge(WORK, ["1of2.json", "2of2.json"], "x"));
		var x = File.getContent(WORK + "/x/mutation.json");
		Assert.equals(0, merge(WORK, ["2of2.json", "1of2.json"], "y"));
		Assert.equals(x, File.getContent(WORK + "/y/mutation.json"));
	}

	function testTheFolderIsMadeAndRelativePathsAreOfTheProjectFolder() {
		twoParts();
		// The project's break is 100 and the score 50%: exit status 1, and the report is written all the same.
		Assert.equals(1, merge(PROJECT, ["1of2.json", "2of2.json"], "a/b/c"));
		Assert.isTrue(FileSystem.exists(WORK + "/a/b/c/mutation.json"));
		Assert.isTrue(FileSystem.exists(WORK + "/a/b/c/mutation.html"));
		Assert.equals("report: ../out/a/b/c/mutation.html", out[2]);
	}

	function testSourcesThatDifferAreAnErrorNamingTheFile() {
		var a = one("src/A.hx", "same", [mutant("aaaaaaaaaaaa", 1, "Killed")]);
		var files:Dynamic = {};
		Reflect.setField(files, "src/A.hx", {language: "haxe", source: "same", mutants: []});
		Reflect.setField(files, "src/B.hx", {language: "haxe", source: "edited", mutants: [mutant("bbbbbbbbbbbb", 1, "Killed")]});
		var b = rep(files);
		var c = one("src/B.hx", "before", [mutant("bbbbbbbbbbbb", 1, "Killed")]);
		write("a.json", a);
		write("b.json", b);
		write("c.json", c);
		Assert.equals(2, merge(WORK, ["a.json", "b.json", "c.json"]));
		Assert.same([], out);
		Assert.equals(1, err.length);
		Assert.isTrue(err[0].startsWith("hxmutate: error: src/B.hx "), err[0]);
		Assert.stringContains("b.json", err[0]);
		Assert.stringContains("c.json", err[0]);
		Assert.isFalse(FileSystem.exists(WORK + "/merged"));
	}

	function testTestFilesAreMerged() {
		var a = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Killed")]);
		a.testFiles = {"t/ATest.hx": {tests: [{id: "t.ATest.one", name: "t.ATest.one"}]}};
		var b = one("src/A.hx", "x", [mutant("aaaaaaaaaaaa", 1, "Killed")]);
		b.testFiles = {"t/ATest.hx": {tests: [{id: "t.ATest.one", name: "t.ATest.one"}, {id: "t.ATest.two", name: "t.ATest.two"}]}, "t/BTest.hx": {tests: [{id: "t.BTest.x", name: "t.BTest.x"}]}};
		write("a.json", a);
		write("b.json", b);
		Assert.equals(0, merge(WORK, ["a.json", "b.json"]));
		var r = merged();
		Assert.same(["t/ATest.hx", "t/BTest.hx"], Reflect.fields(r.testFiles));
		Assert.same(["t.ATest.one", "t.ATest.two"], [for (t in (Reflect.field(r.testFiles, "t/ATest.hx").tests : Array<Dynamic>)) t.id]);
	}

	// --- thresholds.break

	function testBreakOfTheCurrentFolderIsChecked() {
		// 1 killed of 2: 50%. The project's hxmutate.json says break 100.
		write("a.json", one("src/A.hx", "x", [mutant("aaaaaaaaaaa1", 1, "Killed"), mutant("aaaaaaaaaaa2", 2, "Survived")]));
		Assert.equals(1, merge(PROJECT, ["a.json"]));
		Assert.same(["hxmutate: mutation score 50.0% is below thresholds.break, 100"], err);
		// The report is written all the same.
		Assert.isTrue(FileSystem.exists(WORK + "/merged/mutation.json"));
		Assert.equals("report: ../out/merged/mutation.html", out[out.length - 1]);
	}

	function testNoHxmutateJsonNoBreak() {
		write("a.json", one("src/A.hx", "x", [mutant("aaaaaaaaaaa1", 1, "Killed"), mutant("aaaaaaaaaaa2", 2, "Survived")]));
		Assert.equals(0, merge(WORK, ["a.json"]));
		Assert.same([], err);
	}

	function testScoreAtOrAboveBreakPasses() {
		write("a.json", one("src/A.hx", "x", [mutant("aaaaaaaaaaa1", 1, "Killed"), mutant("aaaaaaaaaaa2", 2, "Killed")]));
		Assert.equals(0, merge(PROJECT, ["a.json"]));
		Assert.same([], err);
	}

	// --- errors

	function testErrors() {
		write("a.json", one("src/A.hx", "x", [mutant("aaaaaaaaaaa1", 1, "Killed")]));
		File.saveContent(WORK + "/text.json", "not json");
		File.saveContent(WORK + "/empty.json", "{}");
		var cases:Array<{args:Array<String>, error:String}> = [
			{args: ["a.json"], error: "hxmutate: error: merge needs --out DIR"},
			{args: ["--out", "m"], error: "hxmutate: error: merge needs report files"},
			{args: ["a.json", "--out"], error: "hxmutate: error: --out needs a folder"},
			{args: ["a.json", "--out", "m", "--bogus"], error: "hxmutate: error: unknown option --bogus for merge"},
			{args: ["nope.json", "--out", "m"], error: "hxmutate: error: nope.json: no report file there"},
			{args: ["text.json", "--out", "m"], error: "hxmutate: error: text.json: is not a report"},
			{args: ["empty.json", "--out", "m"], error: "hxmutate: error: empty.json: is not a report written by hxmutate"}
		];
		for (c in cases) {
			out = [];
			err = [];
			Assert.equals(2, Merge.run(WORK, c.args, s -> out.push(s), s -> err.push(s)), c.error);
			Assert.equals(1, err.length, c.error);
			Assert.isTrue(err[0].startsWith(c.error), err[0]);
			Assert.same([], out);
			Assert.isFalse(FileSystem.exists(WORK + "/m"));
		}
	}

	// --- the parts of a real run

	/** The key test of the whole: the parts of a real run, merged, say what the whole run says. **/
	function testPartsOfARealRunMergeToTheWholeRun() {
		function runner(args:Array<String>):Int {
			out = [];
			err = [];
			return Runner.run(PROJECT, Sys.getCwd(), s -> out.push(s), s -> err.push(s), Cli.parse(args));
		}
		Assert.equals(1, runner([]));
		var whole = Json.parse(File.getContent(PROJECT + "/reports/mutation.json"));
		var wholeSummary = out.filter(l -> l.startsWith("hxmutate: 8 mutants") || l.startsWith("mutation score"));
		var wholeSurvivors = File.getContent(PROJECT + "/reports/survivors.txt");
		FileSystem.deleteFile(PROJECT + "/reports/mutation.json");
		for (k in 1...4) {
			Assert.equals(0, runner(["--shard", '$k/3']));
			File.copy(PROJECT + '/reports/mutation-${k}of3.json', WORK + '/${k}of3.json');
		}
		Assert.equals(1, merge(PROJECT, ["3of3.json", "1of3.json", "2of3.json"]));
		Assert.same(["hxmutate: mutation score " + wholeSummary[1].substr("mutation score: ".length).split(" ")[0] + " is below thresholds.break, 100"], err);
		var r = merged();
		var a = mutantsOf(whole, "src/Calc.hx"), b = mutantsOf(r, "src/Calc.hx");
		Assert.equals(8, b.length);
		// Every mutant of the whole run, once, with its status. (Mutants at one place are in the order of their ids here.)
		var of = (ms:Array<Dynamic>) -> [for (m in ms) m.id + " " + m.status + " " + m.location.start.line];
		var x = of(a), y = of(b);
		x.sort((p, q) -> p < q ? -1 : p > q ? 1 : 0);
		y.sort((p, q) -> p < q ? -1 : p > q ? 1 : 0);
		Assert.same(x, y);
		Assert.same([for (m in b) m.location.start.line], [for (m in a) m.location.start.line]);
		Assert.same(wholeSummary, out.filter(l -> l.startsWith("hxmutate: 8 mutants") || l.startsWith("mutation score")));
		// The survivors list of the merged report has the lines of the whole run's (mutants at one place may be in another order).
		Assert.isTrue(wholeSurvivors.indexOf("to look at in") > 0, wholeSurvivors);
		var l = File.getContent(WORK + "/merged/survivors.txt").split("\n");
		l.sort((p, q) -> p < q ? -1 : p > q ? 1 : 0);
		var w = wholeSurvivors.split("\n");
		w.sort((p, q) -> p < q ? -1 : p > q ? 1 : 0);
		Assert.same(w, l);
	}
}
