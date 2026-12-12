package browser;

import hxmutate.runner.BrowserRun;
import sys.FileSystem;
import utest.Assert;

/** Runs over the fixtures in `fixtures/browser/`: a `-js` build opened in a browser, with utest and without. **/
class TestBrowser extends FixtureTest {
	/** Runs the fixture with its page named, as an hxml has no way to say it yet (`Plan.make`). **/
	function runInBrowser(fixture:String):Int {
		Sys.putEnv("HXMUTATE_PAGE", "page/index.html");
		var status = try run(fixture) catch (e:Dynamic) {
			Sys.putEnv("HXMUTATE_PAGE", "");
			throw e;
		}
		Sys.putEnv("HXMUTATE_PAGE", "");
		return status;
	}

	/** Each mutant of `file` as `LINE STATUS`, in the report's order. **/
	function mutantsOf(fixture:String, file:String):Array<String> {
		var mutants:Array<Dynamic> = Reflect.field(report(fixture).files, file).mutants;
		return [for (m in mutants) m.location.start.line + " " + m.status];
	}

	function assertNothingLeft(fixture:String) {
		Assert.same([], BrowserRun.left([FileSystem.fullPath("fixtures/" + fixture) + "/.hxmutate/browser"]));
		Assert.isFalse(FileSystem.exists("fixtures/" + fixture + "/.hxmutate"));
	}

	/** The same statuses as the same project on Node (`jsnode/utest`), a hang included. **/
	function testUtestInABrowser() {
		if (!Skip.haveBrowser())
			return;
		Assert.equals(0, runInBrowser("browser/utest"), err.join("\n"));
		Assert.same(["3 Killed", "3 Killed", "8 Survived", "14 Killed", "23 Killed", "23 Killed", "23 Killed", "24 Timeout", "30 NoCoverage", "30 NoCoverage"], mutantsOf("browser/utest", "src/Calc.hx"));
		Assert.same(["3 Killed", "7 Survived", "7 Killed"], mutantsOf("browser/utest", "src/Words.hx"));
		var survivors = readText("fixtures/browser/utest/reports/survivors.txt");
		Assert.stringContains("Calc.both", survivors);
		Assert.stringContains("Words.longer", survivors);
		// Per-test selection came back through the page: a survivor names the test class that reaches it.
		Assert.stringContains("tests: CalcTest", survivors);
		assertNothingLeft("browser/utest");
	}

	/** An error no test catches (a timer's callback throws) fails the run: Killed, where a run that heard nothing would be Timeout. **/
	function testAnUncaughtErrorKillsTheMutant() {
		if (!Skip.haveBrowser())
			return;
		Assert.equals(0, runInBrowser("browser/error"), err.join("\n"));
		// Line 8's `==` and `true` make the timer's callback throw. `{}` on line 7 and `false` on line 8 pass.
		Assert.same(["7 Survived", "8 Killed", "8 Killed", "8 Survived"], mutantsOf("browser/error", "src/Late.hx"));
		assertNothingLeft("browser/error");
	}

	function testAFailingTestIsAnError() {
		if (!Skip.haveBrowser())
			return;
		Assert.equals(2, runInBrowser("browser/failing"));
		Assert.stringContains("the tests fail with no mutant active", err[0]);
		assertNothingLeft("browser/failing");
	}

	/** A page has no exit status: without a framework hxmutate knows, nothing can say how the tests went. **/
	function testWithNoFrameworkItIsAnError() {
		if (!Skip.haveBrowser())
			return;
		Assert.equals(2, runInBrowser("browser/plain"));
		Assert.equals(1, err.length);
		Assert.stringContains("needs a test framework hxmutate knows", err[0]);
		assertNothingLeft("browser/plain");
	}
}
