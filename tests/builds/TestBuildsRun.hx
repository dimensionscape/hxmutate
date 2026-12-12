package builds;

import haxe.Json;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	Several builds with the rest of a run (`builds.md`): a run stopped part-way and run again, the worker
	pool, and the saved results of each build.
**/
class TestBuildsRun extends FixtureTest {
	static inline var FIXTURE = "builds/two";
	static inline var DIR = "fixtures/builds/two";
	static inline var SAVED = DIR + "/.hxmutate/saved.jsonl";

	static var whole:Null<{statuses:Array<String>, lines:Array<String>}>;

	function setup() {
		forget();
	}

	function teardown() {
		forget();
	}

	function testAStoppedRunIsContinued() {
		var all = unbroken();
		stop(7);
		var saved = savedLines();
		Assert.isTrue(saved.length >= 8, "a first line and the results: " + saved.length);
		// A result is saved with its build, since a mutant has a result in each build that ran it.
		var builds = [for (l in saved.slice(1)) (Json.parse(l) : Dynamic).build];
		Assert.contains("a", builds);
		Assert.contains("b", builds);
		Assert.equals(0, runWith({}));
		var line = out.filter(l -> l.startsWith("hxmutate: continuing: "));
		Assert.equals(1, line.length);
		Assert.isTrue(~/^hxmutate: continuing: \d+ of 12 mutants already have results$/.match(line[0]), line[0]);
		Assert.same(all.statuses, statusesOf());
		Assert.isFalse(FileSystem.exists(DIR + "/.hxmutate"));
	}

	function testASavedResultIsUsed() {
		unbroken();
		stop(3);
		var saved = savedLines();
		// Build a's first run: edit its result, as TestSaved does.
		var first:Dynamic = Json.parse(saved[1]);
		Assert.equals("a", first.build);
		first.status = first.status == "Killed" ? "Survived" : "Killed";
		saved[1] = Json.stringify(first);
		File.saveContent(SAVED, saved.join("\n") + "\n");
		Assert.equals(0, runWith({}));
		var statuses = statusesOf();
		var id:String = first.id;
		var mine = statuses.filter(s -> s.startsWith(id + " "));
		Assert.equals(1, mine.length);
		// A build that killed it is final; a survivor of a is still run by b.
		if (first.status == "Killed")
			Assert.equals(id + " Killed", mine[0]);
	}

	function testAChangedBuildStartsOver() {
		unbroken();
		stop(3);
		var text = File.getContent(DIR + "/hxmutate.json");
		File.saveContent(DIR + "/hxmutate.json", text + " ");
		try {
			Assert.equals(0, runWith({}));
		} catch (e:Dynamic) {
			File.saveContent(DIR + "/hxmutate.json", text);
			throw e;
		}
		File.saveContent(DIR + "/hxmutate.json", text);
		Assert.equals(1, out.filter(l -> l.startsWith("hxmutate: starting over: hxmutate.json changed")).length);
	}

	function testTheSameResultOnFourWorkers() {
		var all = unbroken();
		Assert.equals(0, runWith({concurrency: 4}));
		Assert.same(all.statuses, statusesOf());
		Assert.isFalse(FileSystem.exists(DIR + "/.hxmutate"));
	}

	/** The estimate counts mutants, as the summary does, and says how many runs they may take. **/
	function testTheEstimateAgreesWithTheRun() {
		Assert.equals(0, runWith({}));
		var estimate = out.filter(l -> l.startsWith("hxmutate: ") && l.indexOf(" to run, ") > 0)[0];
		var summary = out.filter(l -> l.startsWith("hxmutate: ") && l.indexOf(" killed, ") > 0)[0];
		var counted = ~/^hxmutate: (\d+) mutants to run, up to (\d+) runs, /;
		Assert.isTrue(counted.match(estimate), estimate);
		Assert.isTrue(Std.parseInt(counted.matched(2)) > Std.parseInt(counted.matched(1)), estimate);
		// Mutants that are not run (no coverage, compile errors) are in the summary and not in the estimate: never more to run than there are.
		var total = ~/^hxmutate: (\d+) mutants, /;
		Assert.isTrue(total.match(summary), summary);
		Assert.isTrue(Std.parseInt(counted.matched(1)) <= Std.parseInt(total.matched(1)), estimate + " / " + summary);
	}

	// ---- helpers

	function unbroken():{statuses:Array<String>, lines:Array<String>} {
		if (whole == null) {
			Assert.equals(0, runWith({}));
			whole = {statuses: statusesOf(), lines: out.copy()};
		}
		forget();
		return whole;
	}

	/** Runs and ends after `results` runs, with no cleanup, as a crash does. **/
	function stop(results:Int):Void {
		var cwd = Sys.getCwd();
		var seen = 0;
		out = [];
		err = [];
		var stopped = false;
		try {
			Runner.run("fixtures/" + FIXTURE, cwd, s -> {
				out.push(s);
				if (~/^[ab]: \[\d+\/\d+\] /.match(s) && ++seen >= results)
					throw "stop";
			}, s -> err.push(s), {concurrency: 1});
		} catch (e:String) {
			stopped = e == "stop";
		}
		Sys.setCwd(cwd);
		Assert.isTrue(stopped, "the run was stopped");
		Assert.isTrue(FileSystem.exists(SAVED), "results were saved");
	}

	function runWith(o:Options):Int {
		out = [];
		err = [];
		if (o.concurrency == null)
			o.concurrency = 1;
		return Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), o);
	}

	function savedLines():Array<String> {
		var lines = readText(SAVED).split("\n");
		lines.pop();
		return lines;
	}

	function statusesOf():Array<String> {
		var r = report(FIXTURE);
		var files = Reflect.fields(r.files);
		files.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		var list = [];
		for (f in files)
			for (m in (Reflect.field(r.files, f).mutants : Array<Dynamic>))
				list.push(m.id + " " + m.status);
		return list;
	}

	function forget():Void {
		clear(DIR + "/.hxmutate");
		clear(DIR + "/reports");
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
