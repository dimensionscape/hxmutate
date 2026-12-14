package configfile;

import hxmutate.runner.Cli;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	`--config FILE` (`projects.md`, "Another config file"): the configuration is read from FILE, and
	each config file keeps its own saved results. A run is stopped by a `print` that throws after
	some results, which ends it the way a crash does, with no cleanup.
**/
class TestConfigFile extends FixtureTest {
	static inline var FIXTURE = "configfile/two";
	static inline var DIR = "fixtures/configfile/two";

	function setup() {
		forget();
	}

	function teardown() {
		forget();
	}

	function testParse() {
		Assert.equals("other.json", Cli.parse(["--config", "other.json"]).config);
		Assert.isNull(Cli.parse([]).config);
		Assert.notNull(Cli.parse(["--config"]).error);
		Assert.notNull(Cli.parse(["--config", "--fresh"]).error);
		Assert.stringContains("--config", Cli.help());
	}

	function testTheNamedFileIsRead() {
		Assert.equals(0, runWith({config: "other.json"}));
		Assert.isTrue(FileSystem.exists(DIR + "/reports-b/mutation.json"));
		Assert.isFalse(FileSystem.exists(DIR + "/reports-a"));
	}

	function testTheDefaultFileIsStillRead() {
		Assert.equals(0, runWith({}));
		Assert.isTrue(FileSystem.exists(DIR + "/reports-a/mutation.json"));
		Assert.isFalse(FileSystem.exists(DIR + "/reports-b"));
	}

	function testAMissingFileIsAnErrorThatNamesIt() {
		Assert.equals(2, runWith({config: "nowhere.json"}));
		Assert.equals(1, err.length);
		Assert.stringContains("nowhere.json", err[0]);
		Assert.isFalse(FileSystem.exists(DIR + "/reports-a"));
	}

	function testAnUnreadableFileIsAnErrorThatNamesIt() {
		// A folder has the name but can't be read as a file.
		FileSystem.createDirectory(DIR + "/folder.json");
		try {
			Assert.equals(2, runWith({config: "folder.json"}));
			Assert.stringContains("folder.json", err.join("\n"));
		} catch (e:Dynamic) {
			FileSystem.deleteDirectory(DIR + "/folder.json");
			throw e;
		}
		FileSystem.deleteDirectory(DIR + "/folder.json");
	}

	function testAStoppedRunOfOneConfigIsLeftAloneByTheOther() {
		stop("other.json", 3);
		var other = savedOf("other.json");
		var before = File.getContent(other);
		// A run with the default config doesn't continue it, doesn't start it over, and doesn't remove it.
		Assert.equals(0, runWith({}));
		Assert.equals(0, out.filter(l -> l.startsWith("hxmutate: continuing") || l.startsWith("hxmutate: starting over")).length, out.join("\n"));
		Assert.isTrue(FileSystem.exists(other));
		Assert.equals(before, File.getContent(other));
		Assert.isTrue(FileSystem.exists(DIR + "/reports-a/mutation.json"));
		// The other config's own next run continues its own stopped run.
		Assert.equals(0, runWith({config: "other.json"}));
		Assert.equals(1, out.filter(l -> l.startsWith("hxmutate: continuing: ")).length, out.join("\n"));
		Assert.isFalse(FileSystem.exists(other));
	}

	function testAFailedRunOfOneConfigLeavesTheOthersResults() {
		stop("other.json", 3);
		var before = File.getContent(savedOf("other.json"));
		Assert.equals(2, runWith({mutate: ["nowhere/*.hx"]}));
		Assert.equals(before, File.getContent(savedOf("other.json")));
	}

	function testTheDefaultsStoppedRunIsLeftAloneByAnother() {
		stop(null, 3);
		var before = File.getContent(DIR + "/.hxmutate/saved.jsonl");
		Assert.equals(0, runWith({config: "other.json"}));
		Assert.equals(0, out.filter(l -> l.startsWith("hxmutate: continuing") || l.startsWith("hxmutate: starting over")).length, out.join("\n"));
		Assert.equals(before, File.getContent(DIR + "/.hxmutate/saved.jsonl"));
	}

	function testNamingTheDefaultFileIsTheDefault() {
		stop(null, 3);
		Assert.equals(0, runWith({config: "hxmutate.json"}));
		Assert.equals(1, out.filter(l -> l.startsWith("hxmutate: continuing: ")).length, out.join("\n"));
	}

	// ---- helpers

	/** The saved results of a run with the config file `file` (null: the default), found by looking for them. **/
	function savedOf(file:Null<String>):String {
		if (file == null)
			return DIR + "/.hxmutate/saved.jsonl";
		var stem = haxe.io.Path.withoutExtension(file);
		for (f in FileSystem.readDirectory(DIR))
			if (f.startsWith(".hxmutate-" + stem) && FileSystem.exists(DIR + "/" + f + "/saved.jsonl"))
				return DIR + "/" + f + "/saved.jsonl";
		return DIR + "/.hxmutate-" + stem + "/saved.jsonl";
	}

	function stop(file:Null<String>, results:Int):Void {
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
			}, s -> err.push(s), {concurrency: 1, config: file});
		} catch (e:String) {
			stopped = e == "stop";
		}
		Sys.setCwd(cwd);
		Assert.isTrue(stopped, "the run was stopped");
		Assert.isTrue(FileSystem.exists(savedOf(file)), "results were saved");
	}

	function runWith(o:Options):Int {
		out = [];
		err = [];
		if (o.concurrency == null)
			o.concurrency = 1;
		return Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), o);
	}

	function forget():Void {
		for (f in FileSystem.readDirectory(DIR))
			if (f.startsWith(".hxmutate") || f.startsWith("reports"))
				clear(DIR + "/" + f);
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
