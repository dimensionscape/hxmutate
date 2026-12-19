package saved;

import haxe.Json;
import hxmutate.runner.Cli;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	Continuing a stopped run (`workers.md`, "Continuing a stopped run"). A run is stopped by a
	`print` that throws after some results: the run ends the way a crash does, with no cleanup, so
	what it saved is what is left.
**/
class TestSaved extends FixtureTest {
	static inline var FIXTURE = "saved/calc";
	static inline var DIR = "fixtures/saved/calc";
	static inline var SAVED = DIR + "/.hxmutate/saved.jsonl";

	/** The statuses and the progress lines of a run that wasn't stopped. **/
	static var whole:Null<{statuses:Array<String>, lines:Array<String>}>;

	function testParse() {
		Assert.isTrue(Cli.parse(["--fresh"]).fresh);
		Assert.isNull(Cli.parse([]).fresh);
		Assert.isNull(Cli.parse(["--fresh"]).error);
	}

	function setup() {
		forget();
	}

	function teardown() {
		forget();
	}

	function testAFinishedRunLeavesNothingSaved() {
		var all = unbroken();
		Assert.isTrue(all.statuses.length >= 8);
		Assert.isTrue(Left.nothing(DIR + "/.hxmutate"));
	}

	function testAStoppedRunIsContinued() {
		var all = unbroken();
		stop(3);
		var saved = savedLines();
		Assert.isTrue(saved.length >= 4, "a first line and the results: " + saved.length);
		// A saved result is not run again: the report shows what was saved.
		var first:Dynamic = Json.parse(saved[1]);
		first.status = first.status == "Killed" ? "Survived" : "Killed";
		saved[1] = Json.stringify(first);
		File.saveContent(SAVED, saved.join("\n") + "\n");
		Assert.equals(0, runWith({}));
		var line = out.filter(l -> l.startsWith("hxmutate: continuing: "));
		Assert.equals(1, line.length);
		Assert.isTrue(~/^hxmutate: continuing: \d+ of \d+ mutants already have results$/.match(line[0]), line[0]);
		var statuses = statusesOf();
		Assert.equals(all.statuses.length, statuses.length);
		var changed = [for (i in 0...statuses.length) if (statuses[i] != all.statuses[i]) i];
		Assert.equals(1, changed.length, "only the edited result differs");
		Assert.stringContains(first.id + " " + first.status, statuses[changed[0]]);
		Assert.same(notResults(all.lines), notResults(progress()).filter(l -> !l.startsWith("hxmutate: continuing")));
		Assert.isTrue(Left.nothing(DIR + "/.hxmutate"));
	}

	function testTheReportIsTheSameAsAnUnbrokenRuns() {
		var all = unbroken();
		stop(5);
		Assert.equals(0, runWith({}));
		// The run that continues uses the build the stopped run made (`workers.md`, "Continuing a stopped run").
		Assert.contains("hxmutate: using the last build: nothing it was made from has changed", out);
		Assert.same(all.statuses, statusesOf());
		Assert.same(all.lines, progress().filter(l -> !l.startsWith("hxmutate: continuing")));
		Assert.isTrue(Left.nothing(DIR + "/.hxmutate"));
	}

	function testAHalfWrittenLastLineIsDropped() {
		var all = unbroken();
		stop(4);
		var kept = savedLines().length - 1;
		var o = File.append(SAVED);
		o.writeString("{\"id\":\"ab12");
		o.close();
		Assert.equals(0, runWith({}));
		Assert.equals(1, out.filter(l -> l.startsWith("hxmutate: continuing: ")).length);
		Assert.same(all.statuses, statusesOf());
		Assert.isTrue(kept >= 4);
	}

	function testASourceThatChangedStartsOver() {
		unbroken();
		stop(3);
		var path = DIR + "/src/Gate.hx";
		var text = File.getContent(path);
		try {
			File.saveContent(path, text + "\n// edited\n");
			Assert.equals(0, runWith({}));
		} catch (e:Dynamic) {
			File.saveContent(path, text);
			throw e;
		}
		File.saveContent(path, text);
		Assert.isTrue(out.indexOf("hxmutate: starting over: src/Gate.hx changed since the stopped run") >= 0, out.join("\n"));
		Assert.equals(0, out.filter(l -> l.startsWith("hxmutate: continuing")).length);
		Assert.isTrue(Left.nothing(DIR + "/.hxmutate"));
	}

	function testAChangedConfigurationStartsOver() {
		unbroken();
		stop(3);
		var path = DIR + "/hxmutate.json";
		var text = File.getContent(path);
		try {
			File.saveContent(path, "{\"hxml\": \"test.hxml\", \"timeoutMS\": 6000}\n");
			Assert.equals(0, runWith({}));
		} catch (e:Dynamic) {
			File.saveContent(path, text);
			throw e;
		}
		File.saveContent(path, text);
		Assert.isTrue(out.indexOf("hxmutate: starting over: hxmutate.json changed since the stopped run") >= 0, out.join("\n"));
	}

	function testChangedOptionsStartOver() {
		unbroken();
		stop(3);
		Assert.equals(0, runWith({mutate: ["src/Calc.hx"]}));
		Assert.isTrue(out.indexOf("hxmutate: starting over: the options on the command line changed since the stopped run") >= 0, out.join("\n"));
	}

	function testFreshStartsOver() {
		var all = unbroken();
		stop(3);
		var saved = savedLines();
		var first:Dynamic = Json.parse(saved[1]);
		first.status = first.status == "Killed" ? "Survived" : "Killed";
		saved[1] = Json.stringify(first);
		File.saveContent(SAVED, saved.join("\n") + "\n");
		Assert.equals(0, runWith({fresh: true}));
		Assert.equals(0, out.filter(l -> l.startsWith("hxmutate: continuing") || l.startsWith("hxmutate: starting over")).length);
		Assert.same(all.statuses, statusesOf());
		Assert.isTrue(Left.nothing(DIR + "/.hxmutate"));
	}

	function testSavedResultsSurviveAFailedAndAListRun() {
		unbroken();
		stop(3);
		var before = File.getContent(SAVED);
		Assert.equals(0, runWith({list: true}));
		Assert.isTrue(FileSystem.exists(SAVED));
		Assert.equals(before, File.getContent(SAVED));
		Assert.equals(2, runWith({mutate: ["nowhere/*.hx"]}));
		Assert.equals(before, File.getContent(SAVED));
	}

	// ---- helpers

	/** The run to compare with, made once. **/
	function unbroken():{statuses:Array<String>, lines:Array<String>} {
		if (whole == null) {
			Assert.equals(0, runWith({}));
			whole = {statuses: statusesOf(), lines: progress()};
		}
		forget();
		return whole;
	}

	/** Runs on one worker and ends after `results` results, with no cleanup, as a crash does. **/
	function stop(results:Int):Void {
		var cwd = Sys.getCwd();
		var seen = 0;
		out = [];
		err = [];
		var stopped = false;
		try {
			Runner.run("fixtures/" + FIXTURE, cwd, s -> {
				out.push(s);
				if (s.startsWith("[") && ++seen >= results)
					throw "stop";
			}, s -> err.push(s), {concurrency: 1});
		} catch (e:String) {
			stopped = e == "stop";
		}
		Sys.setCwd(cwd);
		Assert.isTrue(stopped, "the run was stopped");
		Assert.isTrue(FileSystem.exists(SAVED), "results were saved");
	}

	function runWith(o:hxmutate.runner.Cli.Options):Int {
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

	/** What the run printed, less its time estimate and the line about continuing. **/
	function progress():Array<String> {
		// A continued run uses the build the stopped run made (`workers.md`): the line says so where the whole run's said it was built.
		return [for (l in out) if (l == "hxmutate: using the last build: nothing it was made from has changed") "hxmutate: building the tests" else if (!(l.startsWith("hxmutate: ") && (l.indexOf(" to run") > 0 || l.indexOf(" left, not counting timeouts") > 0))) l];
	}

	/** The lines that don't show a status or a count, for a run with a result that was edited. **/
	function notResults(lines:Array<String>):Array<String> {
		return [for (l in lines) if (!l.startsWith("[") && !~/^hxmutate: \d+ mutants?, /.match(l) && l.indexOf("mutation score") < 0) l];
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

	/** Takes the working folder and the report away. **/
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
