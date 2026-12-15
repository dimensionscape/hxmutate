package incremental;

import haxe.Json;
import hxmutate.runner.Cli;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Config;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	Incremental runs (`incremental.md`, "Incremental runs", "What a result rests on", "What a result doesn't rest on").
	Each test works on a copy of `fixtures/incremental/calc` in `bin/`, after a first run that is made once and kept (`snapshot`):
	an edit to the copy, a second run, and what the summary line says was reused. The fixture has four source files and three
	test classes: `Calc.scaled` calls `Util.twice`, `Spare.next` is reached by no test.
**/
class TestIncremental extends utest.Test {
	static inline var ROOT = "bin/incremental";
	static inline var DIR = ROOT + "/calc";
	static inline var STORE = DIR + "/.hxmutate/incremental.json";

	/** The first run of each kind of project: its folder, kept to start from again. **/
	static var snapshots = new Map<String, String>();

	var out:Array<String>;
	var err:Array<String>;

	function setup() {
		remove(DIR);
	}

	function teardown() {
		remove(DIR);
	}

	// ---- the options

	function testParse() {
		Assert.isTrue(Cli.parse(["--incremental"]).incremental);
		Assert.isTrue(Cli.parse(["--force"]).force);
		Assert.isTrue(Cli.parse(["--incremental", "--force", "--list"]).list);
		Assert.isNull(Cli.parse(["--incremental", "--force"]).error);
		Assert.isNull(Cli.parse([]).incremental);
		Assert.isNull(Cli.parse([]).force);
		var help = Cli.help();
		Assert.stringContains("--incremental", help);
		Assert.stringContains("--force", help);
	}

	function testTheSettingIsAField() {
		Assert.isFalse(Config.parse('{"hxml": "test.hxml"}').incremental);
		Assert.isTrue(Config.parse('{"hxml": "test.hxml", "incremental": true}').incremental);
		var message = try {
			Config.parse('{"hxml": "test.hxml", "incremental": "yes"}');
			"";
		} catch (f:hxmutate.Failure) f.message;
		Assert.stringContains('field "incremental" must be true or false', message);
	}

	// ---- incremental runs

	function testTheFirstRunSavesEveryResultAndReusesNone() {
		var first = start();
		var n = first.length;
		Assert.isTrue(n >= 8, "mutants: " + n);
		Assert.isTrue(FileSystem.exists(STORE), "the results are kept in .hxmutate/");
		var s = summary();
		Assert.equals(n, s.mutants);
		Assert.equals(0, s.reused);
		Assert.equals(n, s.toRun);
		var stored = Reflect.fields(Json.parse(File.getContent(STORE)).results).length;
		Assert.equals(n, stored, "a result for every mutant");
		Assert.isTrue(Lambda.exists(first, m -> m.status == "NoCoverage"));
		Assert.isTrue(Lambda.exists(first, m -> m.status == "Killed"));
		Assert.isTrue(Lambda.exists(first, m -> m.status == "Survived"));
	}

	function testNothingChangedReusesEveryResult() {
		var first = start();
		go({incremental: true});
		var s = summary();
		Assert.equals(first.length, s.mutants);
		Assert.equals(first.length, s.reused);
		Assert.equals(0, s.toRun);
		Assert.same(statuses(first), statuses(mutants()));
		Assert.equals(0, out.filter(l -> l.startsWith("[")).length, "no test run is counted");
		Assert.isTrue(FileSystem.exists(STORE));
	}

	function testAReusedResultIsTheSavedOne() {
		var first = start();
		var m = Lambda.find(first, m -> m.status == "Killed");
		change(m.id, "Survived");
		go({incremental: true});
		Assert.equals(first.length, summary().reused);
		Assert.equals("Survived", Lambda.find(mutants(), x -> x.id == m.id).status);
	}

	function testAnEditedFunctionRunsItsOwnMutants() {
		var first = start();
		var own = first.filter(m -> m.file == "src/Calc.hx" && m.line == 3);
		Assert.isTrue(own.length >= 2);
		edit("src/Calc.hx", "return age >= 18;", "return age >= 18; // edited");
		go({incremental: true});
		var s = summary();
		Assert.equals(first.length, s.mutants);
		Assert.equals(own.length, s.toRun);
		Assert.equals(first.length - own.length, s.reused);
		Assert.same(statuses(first), statuses(mutants()));
	}

	function testAnEditedTestClassRunsTheMutantsItCovers() {
		var first = start();
		var covered = first.filter(m -> Lambda.exists(m.coveredBy, t -> t.startsWith("GateTest.")));
		Assert.isTrue(covered.length >= 2);
		Assert.isTrue(covered.length < first.length - 2);
		edit("test/GateTest.hx", "function testOpen()", "// edited\n\tfunction testOpen()");
		go({incremental: true});
		var s = summary();
		Assert.equals(covered.length, s.toRun);
		Assert.equals(first.length - covered.length, s.reused);
		Assert.same(statuses(first), statuses(mutants()));
	}

	function testAnEditedCalleeLeavesItsCallersResultsReused() {
		var first = start();
		var callee = first.filter(m -> m.file == "src/Util.hx");
		var caller = first.filter(m -> m.file == "src/Calc.hx" && m.line == 7);
		Assert.isTrue(callee.length >= 1);
		Assert.isTrue(caller.length >= 1);
		// Calc.scaled is reached by CalcTest only: an edit of Util.twice touches neither it nor the test.
		var killed = Lambda.find(caller, m -> m.status == "Killed");
		Assert.notNull(killed);
		change(killed.id, "Survived");
		edit("src/Util.hx", "return a + a;", "return a + a; // edited");
		go({incremental: true});
		var s = summary();
		Assert.equals(callee.length, s.toRun);
		Assert.equals(first.length - callee.length, s.reused);
		var now = mutants();
		Assert.equals("Survived", Lambda.find(now, m -> m.id == killed.id).status, "the earlier result of the caller's mutant is kept");
		for (m in callee)
			Assert.equals(m.status, Lambda.find(now, x -> x.id == m.id).status);
	}

	function testANoCoverageResultRestsOnNoTestReachingTheMutant() {
		var first = start();
		var spare = first.filter(m -> m.file == "src/Spare.hx");
		Assert.isTrue(spare.length >= 1);
		for (m in spare)
			Assert.equals("NoCoverage", m.status);
		var covered = first.filter(m -> Lambda.exists(m.coveredBy, t -> t.startsWith("GateTest.")));
		// A test now reaches Spare.next: its mutants are run, and so are those of the edited test class.
		edit("test/GateTest.hx", "function testOpen() {", "function testOpen() {\n\t\tSpare.next(1);");
		go({incremental: true});
		var s = summary();
		Assert.equals(covered.length + spare.length, s.toRun);
		for (m in mutants().filter(m -> m.file == "src/Spare.hx"))
			Assert.notEquals("NoCoverage", m.status);
	}

	function testWithoutPerTestCoverageAnEditedTestFileRunsEveryMutant() {
		var first = start("all");
		var spare = first.filter(m -> m.status == "NoCoverage");
		Assert.isTrue(spare.length >= 1);
		go({incremental: true});
		Assert.equals(first.length, summary().reused);
		edit("test/UtilTest.hx", "function testTwice()", "// edited\n\tfunction testTwice()");
		go({incremental: true});
		var s = summary();
		// A NoCoverage result rests on the mutant's function and on no test reaching it, not on the test files.
		Assert.equals(first.length - spare.length, s.toRun);
		Assert.equals(spare.length, s.reused);
		Assert.same(statuses(first), statuses(mutants()));
	}

	function testAChangedConfigurationRunsEveryMutant() {
		var first = start();
		configure({timeoutMS: 6000});
		go({incremental: true});
		var s = summary();
		Assert.equals(first.length, s.toRun);
		Assert.equals(0, s.reused);
	}

	function testConcurrencyAndReportDirAreNotPartOfIt() {
		var first = start();
		configure({concurrency: 2, reportDir: "other"});
		go({incremental: true});
		var s = summary();
		Assert.equals(first.length, s.reused);
		Assert.equals(0, s.toRun);
		Assert.isTrue(FileSystem.exists(DIR + "/other/mutation.json"));
	}

	/** `"incremental": true` in hxmutate.json is the same run as `--incremental`: results saved without it are reused with it. **/
	function testIncrementalInTheConfigIsNotPartOfIt() {
		var first = start();
		configure({incremental: true});
		go({});
		var s = summary();
		Assert.equals(first.length, s.reused);
		Assert.equals(0, s.toRun);
	}

	function testForceRunsEveryMutantAndSavesFreshResults() {
		var first = start();
		var m = Lambda.find(first, m -> m.status == "Killed");
		change(m.id, "Survived");
		go({incremental: true, force: true});
		var s = summary();
		Assert.equals(first.length, s.toRun);
		Assert.equals(0, s.reused);
		Assert.equals(m.status, Lambda.find(mutants(), x -> x.id == m.id).status);
		var saved = Reflect.field(Json.parse(File.getContent(STORE)).results, m.id);
		Assert.equals(m.status, saved.status);
	}

	function testTheSettingWorksLikeTheOption() {
		FileSystem.createDirectory(ROOT);
		copy("fixtures/incremental/calc", DIR);
		configure({incremental: true});
		go({});
		Assert.isTrue(FileSystem.exists(STORE));
		Assert.equals(0, summary().reused);
		go({});
		var s = summary();
		Assert.equals(s.mutants, s.reused);
	}

	function testARunWithoutTheOptionKeepsAndUsesNothing() {
		var first = start();
		var before = File.getContent(STORE);
		var m = Lambda.find(first, m -> m.status == "Killed");
		change(m.id, "Survived");
		var tampered = File.getContent(STORE);
		go({});
		Assert.equals(0, out.filter(l -> ~/^hxmutate: \d+ mutants: \d+ results reused/.match(l)).length);
		Assert.equals(m.status, Lambda.find(mutants(), x -> x.id == m.id).status, "the result of a run, not the saved one");
		Assert.equals(tampered, File.getContent(STORE), "the saved results are left as they were");
		Assert.notEquals(before, tampered);
		// A run that lists the mutants leaves them too.
		go({incremental: true, list: true});
		Assert.equals(tampered, File.getContent(STORE));
	}

	function testAFirstRunWithoutTheOptionSavesNothing() {
		FileSystem.createDirectory(ROOT);
		copy("fixtures/incremental/calc", DIR);
		go({});
		Assert.isFalse(FileSystem.exists(DIR + "/.hxmutate"));
	}

	// ---- helpers

	/**
		A copy of the fixture, after one incremental run, in `DIR`. `kind` is "" for the fixture as it is, or `coverageAnalysis`'s
		value for a copy that sets it. The first run of each kind is made once.
	**/
	function start(kind = ""):Array<Mut> {
		FileSystem.createDirectory(ROOT);
		var snap = snapshots.get(kind);
		if (snap == null) {
			copy("fixtures/incremental/calc", DIR);
			if (kind != "")
				configure({coverageAnalysis: kind});
			go({incremental: true});
			snap = ROOT + "/first" + (kind == "" ? "" : "-" + kind);
			remove(snap);
			copy(DIR, snap);
			snapshots.set(kind, snap);
		} else {
			copy(snap, DIR);
		}
		return mutants();
	}

	function go(o:Options):Int {
		out = [];
		err = [];
		if (o.concurrency == null)
			o.concurrency = 1;
		var status = Runner.run(DIR, Sys.getCwd(), s -> out.push(s), s -> err.push(s), o);
		Assert.equals(0, status, err.join("\n"));
		return status;
	}

	/** The numbers of the line `hxmutate: N mutants: R results reused, M to run`. **/
	function summary():{mutants:Int, reused:Int, toRun:Int} {
		var found = [];
		var re = ~/^hxmutate: (\d+) mutants: (\d+) results reused, (\d+) to run$/;
		for (l in out)
			if (re.match(l))
				found.push({mutants: Std.parseInt(re.matched(1)), reused: Std.parseInt(re.matched(2)), toRun: Std.parseInt(re.matched(3))});
		Assert.equals(1, found.length, "one summary line of the reuse: " + out.join("\n"));
		return found.length == 0 ? {mutants: -1, reused: -1, toRun: -1} : found[0];
	}

	/** The mutants of the last report, in its order. **/
	function mutants():Array<Mut> {
		var r:Dynamic = Json.parse(File.getContent(DIR + "/" + (FileSystem.exists(DIR + "/other/mutation.json") ? "other" : "reports") + "/mutation.json"));
		var files = Reflect.fields(r.files);
		files.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		var list:Array<Mut> = [];
		for (f in files)
			for (m in (Reflect.field(r.files, f).mutants : Array<Dynamic>))
				list.push({id: m.id, file: f, line: m.location.start.line, status: m.status, coveredBy: m.coveredBy == null ? [] : m.coveredBy});
		return list;
	}

	function statuses(list:Array<Mut>):Array<String> {
		return [for (m in list) m.id + " " + m.status];
	}

	/** Changes the saved result of a mutant, as an edit of `incremental.json` would. **/
	function change(id:String, status:String):Void {
		var data:Dynamic = Json.parse(File.getContent(STORE));
		var entry = Reflect.field(data.results, id);
		Assert.notNull(entry, "a saved result for " + id);
		entry.status = status;
		File.saveContent(STORE, Json.stringify(data));
	}

	/** Sets fields of the copy's `hxmutate.json`. **/
	function configure(fields:Dynamic):Void {
		var path = DIR + "/hxmutate.json";
		var data:Dynamic = Json.parse(File.getContent(path));
		for (f in Reflect.fields(fields))
			Reflect.setField(data, f, Reflect.field(fields, f));
		File.saveContent(path, Json.stringify(data));
	}

	function edit(file:String, from:String, to:String):Void {
		var path = DIR + "/" + file;
		var text = File.getContent(path).replace("\r", "");
		Assert.isTrue(text.indexOf(from) >= 0, '$from is in $file');
		File.saveContent(path, text.replace(from, to));
	}

	static function copy(from:String, to:String):Void {
		if (!FileSystem.exists(to))
			FileSystem.createDirectory(to);
		for (f in FileSystem.readDirectory(from)) {
			var a = from + "/" + f, b = to + "/" + f;
			if (FileSystem.isDirectory(a))
				copy(a, b);
			else
				File.copy(a, b);
		}
	}

	static function remove(path:String):Void {
		if (!FileSystem.exists(path))
			return;
		for (f in FileSystem.readDirectory(path)) {
			var p = path + "/" + f;
			if (FileSystem.isDirectory(p))
				remove(p);
			else
				FileSystem.deleteFile(p);
		}
		FileSystem.deleteDirectory(path);
	}
}

typedef Mut = {id:String, file:String, line:Int, status:String, coveredBy:Array<String>}
