package builds;

import hxmutate.runner.Runner;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/**
	Several builds in one report (`builds.md`) over `fixtures/builds/two`: build `a` tests `Calc.isAdult`
	(but not at its limit), `Calc.isSenior` and `Calc.sameSide`; build `b` tests `Calc.isAdult` at its limit,
	`Calc.sameSide`, `Calc.isNegative` (inside `#if only_b`) and `Gate`, which `a` never imports.
	No test of either build reaches `Calc.bothOn`.
**/
class TestBuilds extends FixtureTest {
	static inline var FIXTURE = "builds/two";

	/** A mutant of the fixture: its status, `coveredBy` and `killedBy`, by line and replacement. **/
	function mutant(r:Dynamic, file:String, line:Int, replacement:String):Dynamic {
		for (m in (Reflect.field(r.files, file).mutants : Array<Dynamic>))
			if (m.location.start.line == line && m.replacement == replacement)
				return m;
		Assert.fail('no mutant $file:$line $replacement');
		return null;
	}

	function setup() {
		forget();
	}

	function teardown() {
		forget();
	}

	function testOneStatusPerMutant() {
		var done = once();
		var r = done.report;
		var all:Array<Dynamic> = [];
		for (f in Reflect.fields(r.files))
			all = all.concat(Reflect.field(r.files, f).mutants);
		Assert.equals(12, all.length);
		var ids = [for (m in all) m.id];
		for (i in ids)
			Assert.equals(1, ids.filter(j -> j == i).length);
		Assert.isFalse(FileSystem.exists("fixtures/builds/two/.hxmutate"));
		Assert.equals("hxmutate: 12 mutants, 8 killed, 0 timeout, 3 survived, 1 no coverage, 0 compile errors", done.out.filter(l -> l.startsWith("hxmutate: 12 mutants"))[0]);
	}

	function testEachBuildIsNamedBeforeItIsBuilt() {
		var o = once().out;
		var names = [for (l in o) if (l.startsWith("hxmutate: building ")) l.substr(19)];
		Assert.equals(2, names.length);
		Assert.isFalse(o.indexOf("hxmutate: building the tests") >= 0);
		for (n in names)
			Assert.isTrue(o.indexOf('hxmutate: $n: running the tests without mutants') > o.indexOf('hxmutate: building $n'));
	}

	function testAMutantIsKilledIfEitherBuildKillsIt() {
		var r = once().report;
		// Build a doesn't check the limit; build b does.
		var m = mutant(r, "src/Calc.hx", 3, "age > 18");
		Assert.equals("Killed", m.status);
		Assert.same(["b:CalcTest.testAdult"], m.killedBy);
		// Both kill this one; the first build's test is the one named.
		m = mutant(r, "src/Calc.hx", 12, "a != b");
		Assert.equals("Killed", m.status);
		Assert.same(["a:CalcTest.testSame"], m.killedBy);
		m = mutant(r, "src/Calc.hx", 3, "age < 18");
		Assert.same(["a:CalcTest.testAdult"], m.killedBy);
	}

	function testTestsAreNamedWithTheirBuild() {
		var r = once().report;
		Assert.same(["a:CalcTest.testAdult", "b:CalcTest.testAdult"], mutant(r, "src/Calc.hx", 3, "age > 18").coveredBy);
		Assert.same(["a:CalcTest.testSenior"], mutant(r, "src/Calc.hx", 8, "age > 65").coveredBy);
		Assert.same(["b:GateTest.testOpen"], mutant(r, "src/Gate.hx", 4, "level >= 2").coveredBy);
		Assert.same([], mutant(r, "src/Calc.hx", 17, "a || b").coveredBy);
		var names = [for (f in Reflect.fields(r.testFiles)) for (t in (Reflect.field(r.testFiles, f).tests : Array<Dynamic>)) t.name];
		names.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		Assert.same([
			"a:CalcTest.testAdult", "a:CalcTest.testSame", "a:CalcTest.testSenior", "b:CalcTest.testAdult", "b:CalcTest.testNegative", "b:CalcTest.testSame",
			"b:GateTest.testOpen"
		], names);
		var files = [for (f in Reflect.fields(r.testFiles)) f];
		files.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		Assert.same(["CalcTest.hx", "GateTest.hx"], files);
	}

	function testABuildThatDoesNotReachAMutantDoesNotRunIt() {
		var out = once().out;
		// Build a reaches 5 mutants. Build b reaches 8, and a had already killed `a != b`: it runs 7.
		var ran = out.filter(l -> ~/^[ab]: \[\d+\/\d+\] /.match(l));
		Assert.equals(5, ran.filter(l -> l.startsWith("a: ")).length);
		Assert.equals(7, ran.filter(l -> l.startsWith("b: ")).length);
		Assert.equals(1, out.filter(l -> l.startsWith("b: NoCoverage") && l.indexOf("age > 65") > 0).length);
		Assert.isTrue(out.indexOf("a: NoCoverage LogicalOperator src/Calc.hx:17 a || b") >= 0);
	}

	function testAPlaceOneBuildDoesNotCompileIsInTheOthersOnly() {
		var r = once().report;
		// #if only_b: build a has no such function, and the mutant is tested by build b alone.
		var m = mutant(r, "src/Calc.hx", 23, "n <= 0");
		Assert.equals("Survived", m.status);
		Assert.same(["b:CalcTest.testNegative"], m.coveredBy);
		Assert.equals("Killed", mutant(r, "src/Calc.hx", 23, "n >= 0").status);
		// A file build a never imports.
		Assert.equals("Survived", mutant(r, "src/Gate.hx", 4, "level >= 2").status);
		Assert.equals("Killed", mutant(r, "src/Gate.hx", 4, "level <= 2").status);
	}

	function testSurvivorsNameTheirBuilds() {
		var text = once().survivors;
		Assert.stringContains("   tests: a:CalcTest\n", text);
		Assert.stringContains("   tests: b:CalcTest\n", text);
		Assert.stringContains("   tests: b:GateTest\n", text);
		Assert.stringContains("NoCoverage", text);
		Assert.stringContains("4 mutants to look at in 2 files", text);
	}

	function testListIsOneListOfAllTheMutants() {
		var lines = listed();
		Assert.equals(13, lines.length);
		Assert.equals("12 mutants in 2 files", lines[12]);
		// In the order of one build's file: by file, then position.
		var places = [for (l in lines.slice(0, 12)) l.split(" ")[1]];
		Assert.same(["src/Calc.hx:3:10", "src/Calc.hx:3:10", "src/Calc.hx:8:10", "src/Calc.hx:8:10", "src/Calc.hx:12:10", "src/Calc.hx:17:10", "src/Calc.hx:23:10", "src/Calc.hx:23:10", "src/Gate.hx:4:10", "src/Gate.hx:4:10", "src/Gate.hx:4:10", "src/Gate.hx:4:23"], places);
		Assert.isFalse(FileSystem.exists("fixtures/builds/two/.hxmutate"));
	}

	function testTheSameIdsInEveryBuild() {
		// `--only` names a mutant by id: one that build a never compiles is found, and run by build b.
		var id = [for (l in listed()) if (l.indexOf("n <= 0") > 0) l.split(" ")[0]][0];
		Assert.equals(1, runOnly([id]));
		Assert.isTrue(out.filter(l -> l.startsWith("b: [1/1] Survived")).length == 1, out.join("\n"));
		Assert.equals(0, out.filter(l -> l.startsWith("a: ")).length);
		// One that both compile, and a kills: only a runs it.
		var both = [for (l in listed()) if (l.indexOf("a != b") > 0) l.split(" ")[0]][0];
		Assert.equals(0, runOnly([both]));
		Assert.equals(1, out.filter(l -> l.startsWith("a: [1/1] Killed")).length);
		Assert.isFalse(FileSystem.exists("fixtures/builds/two/.hxmutate"));
	}

	function testOnlyAKilledMutantIsZeroAndASurvivorIsOne() {
		var id = [for (l in listed()) if (l.indexOf("age >= 65 -> age > 65") > 0) l.split(" ")[0]][0];
		Assert.equals(1, runOnly([id]));
		Assert.equals(2, runOnly(["000000000000"]));
		Assert.stringContains("no mutant has the id 000000000000", err[0]);
	}

	function testATestPatternNamesABuild() {
		// b runs only GateTest, so it reaches nothing of Calc; a runs everything.
		Assert.equals(0, runWith({tests: ["b:GateTest.*"], concurrency: 1}));
		var r = report(FIXTURE);
		Assert.equals("Survived", mutant(r, "src/Calc.hx", 3, "age > 18").status);
		Assert.same(["a:CalcTest.testAdult"], mutant(r, "src/Calc.hx", 3, "age > 18").coveredBy);
		Assert.equals("NoCoverage", mutant(r, "src/Calc.hx", 23, "n <= 0").status);
		Assert.equals("Killed", mutant(r, "src/Gate.hx", 4, "level <= 2").status);
		Assert.equals("Killed", mutant(r, "src/Calc.hx", 8, "age < 65").status);
	}

	function testAPatternWithNoBuildAppliesToEveryBuild() {
		Assert.equals(0, runWith({tests: ["CalcTest.testAdult"], concurrency: 1}));
		var r = report(FIXTURE);
		Assert.same(["a:CalcTest.testAdult", "b:CalcTest.testAdult"], mutant(r, "src/Calc.hx", 3, "age > 18").coveredBy);
		Assert.equals("NoCoverage", mutant(r, "src/Calc.hx", 12, "a != b").status);
		Assert.equals("NoCoverage", mutant(r, "src/Gate.hx", 4, "level >= 2").status);
	}

	function testAPatternThatNamesNoBuildIsAnError() {
		Assert.equals(2, runWith({tests: ["c:*"], concurrency: 1}));
		Assert.stringContains('names the build "c"', err[0]);
		Assert.isFalse(FileSystem.exists("fixtures/builds/two/.hxmutate"));
		Assert.isFalse(FileSystem.exists("fixtures/builds/two/reports"));
	}

	function testBuildsWithTheirOwnFolders() {
		Assert.equals(0, runWith({}, "builds/kept"));
		var r = report("builds/kept");
		Assert.equals("Killed", mutant(r, "src/Calc.hx", 3, "age > 18").status);
		// Only build two tests sameSide; one reaches nothing of it.
		Assert.equals("Killed", mutant(r, "src/Calc.hx", 7, "a != b").status);
		Assert.same(["two:Main.testSame"], mutant(r, "src/Calc.hx", 7, "a != b").killedBy);
		Assert.same(["two:Main.testSame"], mutant(r, "src/Calc.hx", 7, "a != b").coveredBy);
		Assert.isFalse(FileSystem.exists("fixtures/builds/kept/.hxmutate"));
	}

	function testABuildThatDoesNotBuildIsNamed() {
		Assert.equals(2, runWith({}, "builds/broken"));
		Assert.isTrue(err[0].startsWith("hxmutate: error: build b: "), err[0]);
		Assert.isFalse(FileSystem.exists("fixtures/builds/broken/.hxmutate"));
		Assert.isFalse(FileSystem.exists("fixtures/builds/broken/reports"));
	}

	/** `prepare` (projects.md) with `builds`: each build's own, and the top-level one for a build with none. **/
	function testEachBuildHasItsOwnPrepare() {
		Assert.equals(0, runWith({}, "builds/prepared"));
		Assert.equals("MakeOne", readText("fixtures/builds/prepared/one/out/by.txt"));
		Assert.equals("Make", readText("fixtures/builds/prepared/two/out/by.txt"));
		var r = report("builds/prepared");
		Assert.equals("Killed", mutant(r, "src/Calc.hx", 3, "age > 18").status);
		Assert.equals("Killed", mutant(r, "src/Calc.hx", 7, "a != b").status);
		Assert.same(["one:Main.testAdult"], mutant(r, "src/Calc.hx", 3, "age > 18").coveredBy);
	}

	// ---- helpers

	/** The whole run, made once: what it printed, its report and `survivors.txt`. **/
	static var first:Null<{out:Array<String>, report:Dynamic, survivors:String}>;

	function once() {
		if (first == null) {
			Assert.equals(0, run(FIXTURE));
			first = {out: out.copy(), report: report(FIXTURE), survivors: readText("fixtures/builds/two/reports/survivors.txt")};
		}
		return first;
	}

	function runWith(o:hxmutate.runner.Cli.Options, fixture = FIXTURE):Int {
		out = [];
		err = [];
		return Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), o);
	}

	/** `--list`: the mutants as lines, then the count. **/
	function listed():Array<String> {
		Assert.equals(0, runWith({list: true}));
		return out.copy();
	}

	function runOnly(ids:Array<String>):Int {
		return runWith({only: ids, concurrency: 1});
	}

	function forget():Void {
		for (f in ["two", "kept", "broken", "prepared"])
			for (d in ["/.hxmutate", "/reports", "/one/out", "/two/out"])
				clear("fixtures/builds/" + f + d);
	}

	static function clear(path:String):Void {
		if (!FileSystem.exists(path))
			return;
		for (f in FileSystem.readDirectory(path)) {
			var p = path + "/" + f;
			if (FileSystem.isDirectory(p))
				clear(p);
			else
				FileSystem.deleteFile(p);
		}
		FileSystem.deleteDirectory(path);
	}
}
