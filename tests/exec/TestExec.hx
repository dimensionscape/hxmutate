package exec;

import hxmutate.Failure;
import hxmutate.runner.Exec;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

class TestExec extends utest.Test {
	function testRunsAProgramAndReadsItsOutput() {
		var r = Exec.run("haxe", ["--version"]);
		Assert.equals(0, r.code);
		Assert.isFalse(r.timedOut);
		Assert.notEquals("", (r.stdout + r.stderr).trim());
	}

	function testAProgramThatCantStartIsAFailure() {
		try {
			Exec.run("hxmutate-no-such-program", []);
			Assert.fail("expected a Failure");
		} catch (f:Failure) {
			Assert.stringContains("can't start hxmutate-no-such-program", f.message);
		}
	}

	function testAPathThatIsMissingIsAFailure() {
		try {
			Exec.run("bin/hxmutate-no-such-program", []);
			Assert.fail("expected a Failure");
		} catch (f:Failure) {
			Assert.stringContains("can't start bin/hxmutate-no-such-program", f.message);
		}
	}

	/** A program found on the PATH still starts, also when the PATH names a folder that isn't there first. **/
	function testAProgramFoundOnThePathStarts() {
		var saved = Sys.getEnv("PATH");
		var sep = Sys.systemName() == "Windows" ? ";" : ":";
		Sys.putEnv("PATH", "hxmutate-no-such-dir" + sep + saved);
		try {
			var r = Exec.run("haxe", ["--version"]);
			Assert.equals(0, r.code);
			Assert.isFalse(r.timedOut);
		} catch (e:Dynamic) {
			Sys.putEnv("PATH", saved);
			throw e;
		}
		Sys.putEnv("PATH", saved);
	}

	/**
		On Windows, `haxe` is often a `haxe.cmd` shim (lix, npm) and not a `haxe.exe`: the shell starts
		it, and so must hxmutate. The PATH here holds only the shim's folder and the system folder, so
		`haxe.exe` can't be found by the program that starts processes.
	**/
	function testStartsACmdShimOnWindows() {
		if (Sys.systemName() != "Windows") {
			Assert.isTrue(true);
			return;
		}
		var haxeExe = findOnPath("haxe.exe");
		Assert.notNull(haxeExe, "haxe.exe is on the PATH");
		var shimDir = "bin/exec-shim";
		if (!FileSystem.exists(shimDir))
			FileSystem.createDirectory(shimDir);
		File.saveContent(shimDir + "/haxe.cmd", "@echo off\r\n\"" + haxeExe + "\" %*\r\n");
		var saved = Sys.getEnv("PATH");
		Sys.putEnv("PATH", FileSystem.fullPath(shimDir) + ";" + Sys.getEnv("SystemRoot") + "\\System32");
		try {
			var r = Exec.run("haxe", ["--version"]);
			Assert.equals(0, r.code);
			Assert.stringContains("4.", (r.stdout + r.stderr).trim());
		} catch (e:Dynamic) {
			Sys.putEnv("PATH", saved);
			throw e;
		}
		Sys.putEnv("PATH", saved);
	}

	static function findOnPath(name:String):Null<String> {
		for (dir in (Sys.getEnv("PATH") : String).split(";")) {
			var full = dir + "\\" + name;
			if (dir != "" && FileSystem.exists(full))
				return full;
		}
		return null;
	}
}
