package selection;

import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	The test program changes while the mutants run (`hxmutate.md`, "A test program that changes during the run"), or can't
	start its tests any more (`coverage.md`, "A run that tests nothing"): hxmutate stops with an error, and what the
	runs before it gave is kept. The change is made as the second result is printed.
**/
class TestProgram extends FixtureTest {
	static inline var CHANGED = "hxmutate: error: bin/test.n changed during the run, so it no longer has the mutants. Don't build the tests while hxmutate runs. Run again to continue.";

	/** Runs the variant `v` and calls `change`, in its folder, once two mutants have a result; the exit status. **/
	function changing(v:String, workers:Int, change:() -> Void):Int {
		var seen = 0;
		out = [];
		err = [];
		return Runner.run("fixtures/" + v, Sys.getCwd(), s -> {
			out.push(s);
			if (s.startsWith("[") && ++seen == 2)
				change();
		}, s -> err.push(s), {concurrency: workers});
	}

	/** The run stopped with `error`, kept its two results, and the next one gives the report of a run nothing disturbed. **/
	function continues(v:String, error:String):Void {
		Assert.same([error], err);
		var results = out.filter(l -> l.startsWith("["));
		Assert.equals(2, results.length, results.join("\n"));
		Assert.isFalse(FileSystem.exists("fixtures/" + v + "/reports"));
		Assert.equals(3, readText("fixtures/" + v + "/.hxmutate/saved.jsonl").trim().split("\n").length);
		Assert.equals(0, run(v));
		Assert.equals(1, out.filter(l -> l.startsWith("hxmutate: continuing: 2 of ")).length, out.join("\n"));
		Assert.same(undisturbed(), statuses(v));
	}

	static var whole:Null<Array<String>>;

	function undisturbed():Array<String> {
		if (whole == null) {
			var v = Variant.make("selection/program", "program-whole", {});
			Assert.equals(0, run(v));
			whole = statuses(v);
		}
		return whole;
	}

	function statuses(v:String):Array<String> {
		var found = Variant.statuses(report(v));
		var list = [for (id in found.keys()) id + " " + found.get(id)];
		list.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return list;
	}
	/** Another build of the same tests, with no mutants, over the program: what `haxe test.hxml` does. **/
	static function buildOver():Void
		Assert.equals(0, Sys.command("haxe", ["test.hxml"]));

	function testAProgramBuiltAgainDuringTheRunStopsIt() {
		var v = Variant.make("selection/program", "program-built", {});
		Assert.equals(2, changing(v, 1, buildOver));
		continues(v, CHANGED);
	}

	function testWithNoTestFrameworksHelpItStopsToo() {
		var v = Variant.make("selection/program", "program-off", {coverageAnalysis: "off"});
		Assert.equals(2, changing(v, 1, buildOver));
		Assert.same([CHANGED], err);
		Assert.equals(2, out.filter(l -> l.startsWith("[")).length);
	}

	function testWithSeveralWorkersItStopsToo() {
		var v = Variant.make("selection/program", "program-workers", {});
		Assert.equals(2, changing(v, 2, buildOver));
		Assert.same([CHANGED], err);
	}

	function testAProgramThatIsGoneStopsIt() {
		var v = Variant.make("selection/program", "program-gone", {});
		Assert.equals(2, changing(v, 1, () -> FileSystem.deleteFile("bin/test.n")));
		continues(v, "hxmutate: error: bin/test.n is gone: something deleted it during the run. Run again to continue.");
	}

	function testAFileTheTestCommandsWriteIsNotChecked() {
		var v = Variant.make("selection/program", "program-rewrites", {env: {REWRITES_PROGRAM: "yes"}});
		Assert.equals(0, run(v), err.join("\n"));
		Assert.same(undisturbed(), statuses(v));
	}

	function testTestsThatCanNoLongerStartStopTheRun() {
		var v = Variant.make("selection/program", "program-start", {});
		Assert.equals(2, changing(v, 1, () -> FileSystem.deleteFile("needed.txt")));
		File.saveContent("fixtures/" + v + "/needed.txt", "back");
		continues(v, "hxmutate: error: the tests no longer start, even with no mutant active (exit status 4)");
	}

	function testAMutantThatKeepsTheTestsFromStartingIsKilled() {
		var v = Variant.make("selection/program", "program-mutant", {});
		Assert.equals(0, run(v));
		var mutants:Array<Dynamic> = Reflect.field(report(v).files, "src/Start.hx").mutants;
		var killed = mutants.filter(m -> m.status == "Killed");
		Assert.equals(1, killed.length);
		Assert.equals("exit status 3, no test failed", killed[0].statusReason);
	}
}
