package hxcpp;

import haxe.Timer;
import hxmutate.runner.Build;
import hxmutate.runner.Config;
import hxmutate.runner.Exec;
import hxmutate.runner.Plan;
import hxmutate.runner.Tree;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	hxcpp's build tool can deadlock on Linux after a C++ error and never exit (thread 83f2dfdeea73).
	A build that printed an error and then goes silent is stopped, with all it started, and its output
	is that of a build that failed. `FakeBuild` hangs the same way on any OS.
**/
class TestCppHang extends utest.Test {
	static inline var DIR = "fixtures/hxcpp/out/hang";

	function setupClass() {
		var r = Exec.run("haxe", ["-cp", "src", "-cp", "tests", "-main", "hxcpp.FakeBuild", "-neko", "bin/hxcpp-fakebuild.n"]);
		if (r.code != 0)
			throw "haxe: " + r.stdout + r.stderr;
	}

	static function mkdirs(path:String) {
		if (FileSystem.exists(path))
			return;
		var at = path.lastIndexOf("/");
		if (at > 0)
			mkdirs(path.substr(0, at));
		FileSystem.createDirectory(path);
	}

	function testABuildThatPrintsAnErrorAndHangsIsStoppedAndItsFileLeftOut() {
		// The folder first: on Linux fullPath of a path that isn't there is an error.
		mkdirs(DIR);
		var dir = FileSystem.fullPath(DIR).replace("\\", "/");
		mkdirs(dir + "/cpp/src");
		mkdirs(dir + "/.hxmutate");
		File.saveContent(dir + "/cpp/src/X.cpp", 'void f() {\n\tHX_LOCAL_STACK_FRAME(_hx_pos_ab_1_f,"X","f",0x1,"X.f","X.hx",1,0x2)\n\tHXLINE(   3)\n\tbad();\n}\n');
		var pids = dir + "/pids.txt";
		if (FileSystem.exists(pids))
			FileSystem.deleteFile(pids);
		var plan = Plan.make(FileSystem.fullPath("fixtures/hxcpp/plan").replace("\\", "/"), Config.parse('{"hxml": "test.hxml"}'), Sys.getCwd());
		plan.workDir = dir + "/.hxmutate";
		plan.settingsPath = plan.workDir + "/settings.json";
		plan.manifestPath = plan.workDir + "/mutants.json";
		plan.cppDir = dir + "/cpp";
		plan.typeCheck = {program: "neko", args: ["bin/hxcpp-fakebuild.n", plan.settingsPath, pids]};

		var before = Build.silentAfterCppError;
		Build.silentAfterCppError = 2;
		var start = Timer.stamp();
		var built = null;
		try
			built = Build.run(plan, Config.parse('{"hxml": "test.hxml"}'))
		catch (e:Dynamic) {
			Build.silentAfterCppError = before;
			throw e;
		}
		Build.silentAfterCppError = before;
		var took = Timer.stamp() - start;

		// Stopped about two seconds after the error, not at some limit of the test's.
		Assert.isTrue(took < 20, 'the hung build was stopped after $took seconds');
		var left = [for (m in built.mutants) if (m.excluded) m.key];
		Assert.equals(2, left.length);
		for (k in left) {
			Assert.stringContains("hxm_not_written", built.reasons.get(k));
			Assert.stringContains("(at src/X.hx:3)", built.reasons.get(k));
		}
		// And the process that hung is gone.
		var lines = [for (l in File.getContent(pids).split("\n")) if (l.trim() != "") Std.parseInt(l.trim())];
		Assert.equals(2, lines.length);
		var waited = 0.0;
		while (Tree.alive(lines[0]) && waited < 5) {
			Sys.sleep(0.1);
			waited += 0.1;
		}
		Assert.isFalse(Tree.alive(lines[0]), "the hung build is still running");
	}
}
