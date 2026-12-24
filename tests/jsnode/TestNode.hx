package jsnode;

import haxe.io.Path;
import hxmutate.runner.Exec;
import hxmutate.runner.Tree;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** JS on Node (targets.md): a run over the fixtures in `fixtures/jsnode/`; they need `node` on the PATH. **/
class TestNode extends FixtureTest {
	/** Each mutant of `file` as `LINE STATUS`, in the report's order. **/
	function mutantsOf(fixture:String, file:String):Array<String> {
		var mutants:Array<Dynamic> = Reflect.field(report(fixture).files, file).mutants;
		return [for (m in mutants) m.location.start.line + " " + m.status];
	}

	function testUtestOnNode() {
		Assert.equals(0, run("jsnode/utest"), err.join("\n"));
		// Calc.hx: age >= 18 (2), a && b, the `#if js` branch (true), i < n (3), i++, x > 0 (2).
		// Words.hx: s == "", a.length > b.length (2).
		var calc = mutantsOf("jsnode/utest", "src/Calc.hx");
		Assert.same(["3 Killed", "3 Killed", "8 Survived", "14 Killed", "23 Killed", "23 Killed", "23 Killed", "24 Timeout", "30 NoCoverage", "30 NoCoverage"], calc);
		Assert.same(["3 Killed", "7 Survived", "7 Killed"], mutantsOf("jsnode/utest", "src/Words.hx"));
		var survivors = readText("fixtures/jsnode/utest/reports/survivors.txt");
		Assert.stringContains("Calc.both", survivors);
		Assert.stringContains("Words.longer", survivors);
		Assert.isTrue(FileSystem.exists("fixtures/jsnode/utest/bin/test.js"));
	}

	/** Per-test selection: a mutant of `Calc` never runs `WordsTest`, and the other way round. **/
	function testASelectedRunRunsItsClassesOnly() {
		var log = "fixtures/jsnode/utest/log.txt";
		if (FileSystem.exists(log))
			FileSystem.deleteFile(log);
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", Path.join([Sys.getCwd(), log]));
		var status = run("jsnode/utest");
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", "");
		Assert.equals(0, status);
		var files = report("jsnode/utest").files;
		var calc = [for (m in (Reflect.field(files, "src/Calc.hx").mutants : Array<Dynamic>)) m.id];
		var words = [for (m in (Reflect.field(files, "src/Words.hx").mutants : Array<Dynamic>)) m.id];
		var seen = 0;
		for (l in readText(log).split("\n")) {
			var f = l.split("\t");
			if (f.length < 2)
				continue;
			seen++;
			if (calc.indexOf(f[0]) >= 0)
				Assert.equals("CalcTest", f[1], l);
			if (words.indexOf(f[0]) >= 0)
				Assert.equals("WordsTest", f[1], l);
		}
		Assert.isTrue(seen > 10, "the runs that ran a class: " + seen);
	}

	function testWithNoFrameworkItIsKilledAndSurvives() {
		Assert.equals(0, run("jsnode/plain"), err.join("\n"));
		Assert.same(["3 Killed", "8 Survived", "8 Killed"], mutantsOf("jsnode/plain", "src/Parity.hx"));
		Assert.isTrue(FileSystem.exists("fixtures/jsnode/plain/bin/test.js"));
	}

	function testAFailingTestIsANonZeroStatus() {
		Assert.equals(2, run("jsnode/failing"));
		Assert.stringContains("the tests fail with no mutant active", err[0]);
	}

	/** utest's `Runner` with no report ends the program with no status of its own. **/
	function testAFailingTestWithNoReportIsANonZeroStatus() {
		Assert.equals(2, run("jsnode/noreport"));
		Assert.stringContains("the tests fail with no mutant active", err[0]);
	}

	/** A test run that never ends is stopped at the timeout with the programs it started. **/
	function testATimeoutStopsNodeAndWhatItStarted() {
		var built = Exec.run("haxe", ["-cp", "tests", "-main", "jsnode.Hang", "-js", "bin/jsnode-hang.js"]);
		Assert.equals(0, built.code, built.stdout + built.stderr);
		var pids = "bin/jsnode-hang-pids.txt";
		if (FileSystem.exists(pids))
			FileSystem.deleteFile(pids);
		// On a busy machine Node can take some seconds to start and write the file.
		var r = Exec.run("node", ["bin/jsnode-hang.js", pids], 15);
		Assert.isTrue(r.timedOut);
		var lines = [for (l in readText(pids).split("\n")) if (l.trim() != "") l.trim().split(" ")];
		Assert.equals(3, lines.length);
		for (l in lines) {
			var pid = Std.parseInt(l[1]);
			var waited = 0.0;
			while (Tree.alive(pid) && waited < 5) {
				Sys.sleep(0.1);
				waited += 0.1;
			}
			Assert.isFalse(Tree.alive(pid), l[0] + " " + pid + " is still running");
		}
	}

	function testNoNodeIsAnError() {
		var path = Sys.getEnv("PATH");
		Sys.putEnv("PATH", "");
		var status = try run("jsnode/plain") catch (e:Dynamic) -1;
		Sys.putEnv("PATH", path);
		Assert.equals(2, status);
		Assert.equals(1, err.length);
		Assert.stringContains("node is not on the PATH", err[0]);
		Assert.stringContains("test.hxml builds JS (bin/test.js)", err[0]);
	}
}
