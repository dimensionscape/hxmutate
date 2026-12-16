package setup;

import hxmutate.runner.Baseline;
import hxmutate.UtestHook;
import hxmutate.runner.Cli;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Setup;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** A project's own setup (`projects.md`): `prepare`, `env`, a baseline that runs no test, and `--help`. **/
class TestSetup extends FixtureTest {
	/** The command runs once, in `dir`, before the build reads the hxml it writes. **/
	function testPrepareRunsBeforeTheBuild() {
		var made = "fixtures/setup/prepare/out/test.hxml";
		if (FileSystem.exists(made))
			FileSystem.deleteFile(made);
		Assert.equals(0, run("setup/prepare"));
		Assert.isTrue(FileSystem.exists(made));
		Assert.equals(0, err.length, err.join("\n"));
		Assert.stringContains(" killed, ", out[out.length - 3]);
	}

	/** A status other than 0 stops the run, exit 2, with the command's output. **/
	function testPrepareThatFailsStopsTheRun() {
		Assert.equals(2, run("setup/prepare-fails"));
		Assert.equals(1, err.length, err.join("\n"));
		Assert.stringContains("hxmutate: error: prepare (haxe --run Fail) exited with status 3", err[0]);
		Assert.stringContains("the generator needs a file that isn't there", err[0]);
		Assert.equals(0, out.filter(l -> l.indexOf("mutants to run") >= 0).length);
	}

	/** The tests pass only with the variable set: in the baseline and in the run of every mutant. **/
	function testEnvReachesTheBuildAndEveryRun() {
		Assert.equals(0, run("setup/env"));
		Assert.stringContains(" 0 survived, ", out[out.length - 3]);
		Assert.equals(0, out.filter(l -> l.indexOf(" Survived ") >= 0).length);
		Assert.equals("", Sys.getEnv("HXMUTATE_FIXTURE_ENV") == null ? "" : Sys.getEnv("HXMUTATE_FIXTURE_ENV"), "hxmutate's own environment is as it was");
	}

	function testTheEnvironmentOfARun() {
		var user = ["A" => "1", "B" => "2"];
		Assert.isNull(Setup.environment(null));
		Assert.isNull(Setup.environment(new Map()));
		Assert.equals("2", Setup.environment(user).get("B"));
		var all = Setup.environment(user, ["B" => "run", "C" => "3"]);
		Assert.equals("1", all.get("A"));
		Assert.equals("run", all.get("B"));
		Assert.equals("3", all.get("C"));
		Assert.equals("2", user.get("B"), "the configuration's own map is not changed");
		Assert.equals("3", Setup.environment(new Map(), ["C" => "3"]).get("C"));
	}

	/** A framework hxmutate knows that reported no test: a warning, and nothing else. **/
	function testABaselineThatRunsNoTestWarns() {
		var dir = "fixtures/setup/out";
		if (FileSystem.exists(dir))
			for (f in FileSystem.readDirectory(dir))
				FileSystem.deleteFile(dir + "/" + f);
		else
			FileSystem.createDirectory(dir);
		var plan:PlanData = cast {workDir: dir};
		function warned():Array<String> {
			var lines = [];
			Baseline.warnIfNoTest(plan, s -> lines.push(s));
			return lines;
		}
		// A program that reports to no framework hxmutate knows: no warning.
		Assert.same([], warned());
		// A known framework that reported no test.
		File.saveContent(dir + "/" + UtestHook.FRAMEWORK, "utest");
		Assert.same(["hxmutate: warning: the tests passed with no mutant active, but no test ran: check that the test program starts its tests"], warned());
		// One that reported a test.
		File.saveContent(dir + "/results.txt", "test	CalcTest.testAdult	pass
");
		Assert.same([], warned());
	}

	/** A program judged by its exit status alone has no framework: no warning. **/
	function testAPlainProgramGetsNoWarning() {
		Assert.equals(0, run("setup/env"));
		Assert.equals(-1, out.indexOf(Baseline.NO_TEST));
		Assert.equals(0, out.filter(l -> l.indexOf("warning") >= 0).length);
	}

	/**
		A baseline that ran no test: the warning, and the run goes on with the default `perTest`. No test reached any mutant, so each is
		`NoCoverage` and none is run. The program started and the framework reported nothing, which is not a build that never ran.
	**/
	function testARunGoesOnWhenTheBaselineRanNoTest() {
		Assert.equals(0, run("setup/notest"), err.join("\n"));
		Assert.equals(0, err.length, err.join("\n"));
		Assert.contains(Baseline.NO_TEST, out);
		var summary = out.filter(l -> l.startsWith("hxmutate: ") && l.indexOf(" mutant") > 0 && l.indexOf(" killed, ") > 0)[0];
		Assert.notNull(summary, out.join("\n"));
		Assert.stringContains(" 0 killed, 0 timeout, 0 survived, ", summary);
		Assert.equals(-1, summary.indexOf(", 0 no coverage"), summary);
	}

	function testHelpNamesEachOption() {
		var help = Cli.help();
		for (o in ["--mutate", "--tests", "--list", "--only", "--concurrency", "--fresh", "--version", "--help", "-h"])
			Assert.stringContains(o, help);
	}

	/** `--help` and `-h` print and exit 0, whatever else is on the line. **/
	function testHelpExitsZero() {
		for (flag in ["--help", "-h"]) {
			var r = hxmutate.runner.Exec.run("haxe", ["-cp", "src", "--run", "hxmutate.Run", flag]);
			Assert.equals(0, r.code, r.stderr);
			Assert.stringContains("--concurrency", r.stdout);
		}
	}
}
