package builds;

import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** Each build is kept and used again on its own (`builds.md`): after an edit to one build's tests, only that build is compiled again. **/
class TestBuildsKept extends utest.Test {
	static inline var SCRATCH = "bin/builds-kept-run";

	var out:Array<String>;

	function setup() {
		forget();
		copy("fixtures/builds/kept", SCRATCH);
	}

	function teardown() {
		forget();
	}

	function testAnEditToOneBuildsTestsCompilesThatBuildOnly() {
		Assert.equals(0, go());
		Assert.contains("hxmutate: building one", out);
		Assert.contains("hxmutate: building two", out);
		Assert.equals(0, go());
		Assert.contains("hxmutate: one: using the last build: nothing it was made from has changed", out);
		Assert.contains("hxmutate: two: using the last build: nothing it was made from has changed", out);
		Assert.notContains("hxmutate: building one", out);
		Assert.notContains("hxmutate: building two", out);
		var main = File.getContent(SCRATCH + "/two/Main.hx");
		File.saveContent(SCRATCH + "/two/Main.hx", main + "\n// edited\n");
		Assert.equals(0, go());
		Assert.contains("hxmutate: building two", out);
		Assert.contains("hxmutate: one: using the last build: nothing it was made from has changed", out);
		Assert.notContains("hxmutate: building one", out);
		Assert.notContains("hxmutate: two: using the last build: nothing it was made from has changed", out);
	}

	function go():Int {
		out = [];
		var cwd = Sys.getCwd();
		var status = Runner.run(SCRATCH, cwd, s -> out.push(s), s -> out.push(s), {concurrency: 1});
		Sys.setCwd(cwd);
		return status;
	}

	static function copy(from:String, to:String):Void {
		FileSystem.createDirectory(to);
		for (f in FileSystem.readDirectory(from)) {
			if (f == "bin" || f == ".hxmutate" || f == "reports")
				continue;
			if (FileSystem.isDirectory(from + "/" + f))
				copy(from + "/" + f, to + "/" + f);
			else
				File.copy(from + "/" + f, to + "/" + f);
		}
	}

	static function forget():Void {
		if (FileSystem.exists(SCRATCH))
			hxmutate.Files.deleteAll(SCRATCH);
	}
}
