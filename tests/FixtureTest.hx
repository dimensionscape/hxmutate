import haxe.Json;
import hxmutate.runner.Runner;
import sys.io.File;

/**
	The base of tests that run hxmutate over a fixture project in `fixtures/`. A fixture is named by
	its path under `fixtures/`: `places/basic`. Each run starts the Haxe compiler. Run the tests from
	the folder that holds `src/` and `fixtures/`.
**/
class FixtureTest extends utest.Test {
	var out:Array<String>;
	var err:Array<String>;

	/** Runs hxmutate over `fixtures/FIXTURE` and returns the exit status; `out` and `err` hold what it printed. **/
	function run(fixture:String):Int {
		out = [];
		err = [];
		return Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s));
	}

	/** A text file's content without its `\r`s: a Windows checkout turns `\n` into `\r\n`. **/
	function readText(path:String):String {
		return File.getContent(path).split("\r").join("");
	}

	function report(fixture:String, dir = "reports"):Dynamic {
		return Json.parse(File.getContent('fixtures/$fixture/$dir/mutation.json'));
	}
}
