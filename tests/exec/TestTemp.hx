package exec;

import hxmutate.runner.Cli;
import hxmutate.runner.Exec;
import hxmutate.runner.Runner;
import hxmutate.runner.Watchdog;
import sys.FileSystem;
import utest.Assert;

/**
	"Working files" (hxmutate.md): whatever hxmutate puts in the system's temporary folder is gone
	when the run ends, however it ends. Each run gets a temporary folder of its own (`TEMP` and
	`TMPDIR`), so the test sees only what that run wrote.
**/
class TestTemp extends FixtureTest {
	static var built = false;
	static var n = 0;

	function setupClass() {
		if (built)
			return;
		var r = Exec.run("haxe", ["-cp", "src", "-main", "hxmutate.Run", "-neko", "bin/exec-temp-run.n"]);
		if (r.code != 0)
			throw "haxe: " + r.stdout + r.stderr;
		built = true;
	}

	/** A new empty temporary folder. **/
	static function fresh():String {
		var dir = "bin/temp-" + (n++);
		hxmutate.Files.deleteAll(dir);
		FileSystem.createDirectory(dir);
		return FileSystem.fullPath(dir);
	}

	static function entries(dir:String):Array<String> {
		var all = FileSystem.readDirectory(dir);
		all.sort(Reflect.compare);
		return all;
	}

	/** `neko run.n PROJECT ARGS` as `haxelib run` starts it, with `temp` as the temporary folder. **/
	static function start(temp:String, args:Array<String>):Int {
		var env = ["HAXELIB_RUN" => "1", "TEMP" => temp, "TMP" => temp, "TMPDIR" => temp];
		var r = Exec.run("neko", [FileSystem.fullPath("bin/exec-temp-run.n")].concat(args).concat([FileSystem.fullPath("fixtures/exec/temp")]), 120, null, env);
		return r.code;
	}

	function testAFinishedRunLeavesNothing() {
		var temp = fresh();
		Assert.equals(0, start(temp, []));
		waitEmpty(temp);
		Assert.same([], entries(temp));
	}

	function testARunThatStopsWithAnErrorLeavesNothing() {
		var temp = fresh();
		Assert.equals(2, start(temp, ["--mutate", "nothing/here/*.hx"]));
		waitEmpty(temp);
		Assert.same([], entries(temp));
	}

	/** The watchdog is gone (it ended, or was stopped): the run still takes its folder away. **/
	function testAWatchdogThatIsGoneLeavesNothing() {
		var temp = fresh();
		var saved = [for (k in ["TEMP", "TMP", "TMPDIR"]) k => Sys.getEnv(k)];
		for (k in saved.keys())
			Sys.putEnv(k, temp);
		Watchdog.enable("bin/no-such-module.n");
		var status = -1;
		try
			status = Runner.run("fixtures/exec/temp", Sys.getCwd(), s -> {}, s -> {}, Cli.parse([]))
		catch (e:Dynamic) {}
		Watchdog.enable(null);
		for (k in saved.keys())
			Sys.putEnv(k, saved[k] == null ? "" : saved[k]);
		Assert.equals(0, status);
		Assert.same([], entries(temp));
	}

	/** The watchdog may still be taking its folder away when hxmutate has ended. **/
	static function waitEmpty(dir:String, seconds = 5.0) {
		var waited = 0.0;
		while (entries(dir).length > 0 && waited < seconds) {
			Sys.sleep(0.1);
			waited += 0.1;
		}
	}
}
