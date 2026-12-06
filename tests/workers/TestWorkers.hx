package workers;

import hxmutate.Failure;
import hxmutate.runner.Cli;
import hxmutate.runner.Config;
import hxmutate.runner.Pool;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.thread.Mutex;
import utest.Assert;

using StringTools;

/** Several mutants tested at once (`workers.md`, "Workers", "Telling workers apart"). **/
class TestWorkers extends FixtureTest {
	function testParse() {
		var o = Cli.parse(["--concurrency", "4"]);
		Assert.equals(4, o.concurrency);
		Assert.isNull(o.error);
	}

	function testParseErrors() {
		for (bad in [[], ["0"], ["-2"], ["two"], ["1.5"], ["--list"]])
			Assert.stringContains("--concurrency needs a number of workers", Cli.parse(["--concurrency"].concat(bad)).error);
	}

	function testConfig() {
		Assert.isNull(Config.parse('{"hxml": "test.hxml"}').concurrency);
		Assert.equals(3, Config.parse('{"hxml": "test.hxml", "concurrency": 3}').concurrency);
		for (bad in ["0", "1.5", "\"2\"", "-1", "true"])
			Assert.raises(() -> Config.parse('{"hxml": "test.hxml", "concurrency": $bad}'), Failure);
	}

	function testThePoolRunsEachJobOnce() {
		var seen = [for (_ in 0...40) 0];
		var workers = new Map<Int, Bool>();
		var lock = new Mutex();
		Pool.run(40, 4, (job, worker) -> {
			lock.acquire();
			seen[job]++;
			workers.set(worker, true);
			lock.release();
			Sys.sleep(0.005);
		});
		Assert.same([for (_ in 0...40) 1], seen);
		for (w in workers.keys())
			Assert.isTrue(w >= 1 && w <= 4);
	}

	function testOneWorkerRunsInOrderOnThisThread() {
		var order = [];
		Pool.run(5, 1, (job, worker) -> {
			Assert.equals(1, worker);
			order.push(job);
		});
		Assert.same([0, 1, 2, 3, 4], order);
	}

	function testTheFirstErrorIsThrownOnce() {
		Assert.raises(() -> Pool.run(10, 3, (job, worker) -> if (job == 4) throw "stop"), String);
	}

	/** The report and the progress lines don't depend on the number of workers. The fixture runs on `--interp`, so several compiles run at once too. **/
	function testOneAndFourWorkersGiveTheSameRun() {
		Assert.equals(0, runWith("workers/same", 1));
		var lines = progress(), statuses = statusesOf("workers/same");
		Assert.equals(0, runWith("workers/same", 4));
		Assert.same(lines, progress());
		Assert.same(statuses, statusesOf("workers/same"));
		Assert.isTrue(statuses.length >= 8);
	}

	/** Each run has `HXMUTATE_WORKER`, from 1 to `concurrency`, and no two runs at once have the same. **/
	function testEachRunHasAWorkerOfItsOwn() {
		var runs = "fixtures/workers/files/out/runs";
		clear("fixtures/workers/files/out");
		FileSystem.createDirectory("fixtures/workers/files/out");
		FileSystem.createDirectory(runs);
		Assert.equals(0, runWith("workers/files", 4));
		var names = FileSystem.readDirectory(runs);
		Assert.equals(-1, names.indexOf("none.txt"));
		Assert.isTrue(names.length >= 2, "the runs were shared out: " + names.join(", "));
		for (name in names) {
			var w = Std.parseInt(name.split(".")[0]);
			Assert.isTrue(w != null && w >= 1 && w <= 4, name);
			var words = [for (l in readText('$runs/$name').split("\n")) if (l != "") l];
			for (i in 0...words.length)
				Assert.equals(i % 2 == 0 ? "start" : "end", words[i], '$name: ' + words.join(" "));
		}
	}

	function runWith(fixture:String, workers:Int):Int {
		out = [];
		err = [];
		return Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s), {concurrency: workers});
	}

	/** What the run printed, less its time estimate. **/
	function progress():Array<String> {
		return [for (l in out) if (!(l.startsWith("hxmutate: ") && l.indexOf(" to run, about ") > 0)) l];
	}

	/** `ID STATUS` for each mutant of the report, by file and then in the report's order. **/
	function statusesOf(fixture:String):Array<String> {
		var r = report(fixture);
		var files = Reflect.fields(r.files);
		files.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		var list = [];
		for (f in files)
			for (m in (Reflect.field(r.files, f).mutants : Array<Dynamic>))
				list.push(m.id + " " + m.status);
		return list;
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
