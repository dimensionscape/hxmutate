package browser;

import hxmutate.Failure;
import hxmutate.runner.Browser;
import hxmutate.runner.BrowserRun;
import hxmutate.runner.TestClock;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** `BrowserRun` on small pages (`fixtures/browser/pages`): how a page's run ends, what its server answers, what is left behind. **/
class TestPages extends utest.Test {
	static inline var PAGES = "fixtures/browser/pages";

	function profiles():String {
		return FileSystem.fullPath(PAGES) + "/out/profiles";
	}

	function page(file:String) {
		var folder = FileSystem.fullPath(PAGES).replace("\\", "/");
		return {folder: folder, file: file, browser: Browser.find(null), profiles: folder + "/out/profiles"};
	}

	/** Nothing of the run is left: no browser on its profiles, and no profile folder. **/
	function assertNothingLeft() {
		Assert.same([], BrowserRun.left([profiles()]));
		Assert.isFalse(FileSystem.exists(profiles() + "/run-1"));
	}

	function testAPageThatSaysItEndedWithZero() {
		if (!Skip.haveBrowser())
			return;
		var r = BrowserRun.run(page("pass.html"), 60);
		Assert.equals(0, r.code, r.stdout + r.stderr);
		Assert.isFalse(r.timedOut);
		assertNothingLeft();
	}

	function testAPageThatSaysItEndedWithOne() {
		if (!Skip.haveBrowser())
			return;
		var r = BrowserRun.run(page("fail.html"), 60);
		Assert.equals(1, r.code);
		Assert.isFalse(r.timedOut);
		assertNothingLeft();
	}

	function testAnUncaughtErrorFailsTheRunAndIsSaid() {
		if (!Skip.haveBrowser())
			return;
		var r = BrowserRun.run(page("throws.html"), 60);
		Assert.equals(1, r.code);
		Assert.isFalse(r.timedOut);
		Assert.stringContains("boom from the page", r.stdout);
		assertNothingLeft();
	}

	function testAPageThatNeverEndsIsStoppedAtItsTimeLimitWithItsBrowser() {
		if (!Skip.haveBrowser())
			return;
		var r = BrowserRun.run(page("hang.html"), 4);
		Assert.isTrue(r.timedOut);
		Assert.isNull(r.code);
		Assert.isTrue(r.seconds < 20, "took " + r.seconds);
		assertNothingLeft();
	}

	/** `time.md`, "A time limit for each test": the page is stopped at the limit of the test that loops, long before the run's. **/
	function testAPageIsStoppedAtItsTestsLimit() {
		if (!Skip.haveBrowser())
			return;
		var results = FileSystem.fullPath(PAGES) + "/out/loop.txt";
		if (FileSystem.exists(results))
			FileSystem.deleteFile(results);
		FileSystem.createDirectory(FileSystem.fullPath(PAGES) + "/out");
		var clock = new TestClock(results, {seconds: ["A.quick" => 0.1], factor: 1, plus: 0.9});
		var r = BrowserRun.run(page("loop.html"), 60, ["HXMUTATE_RESULTS" => results], clock);
		Assert.isTrue(r.timedOut);
		Assert.isNull(r.code);
		Assert.equals("start\tA.quick\n", File.getContent(results));
		Assert.isTrue(r.seconds < 45, "took " + r.seconds);
		assertNothingLeft();
	}

	function testTheServerAnswersOnlyWhatTheRunWasGiven() {
		if (!Skip.haveBrowser())
			return;
		var results = FileSystem.fullPath(PAGES) + "/out/results.txt";
		if (FileSystem.exists(results))
			FileSystem.deleteFile(results);
		FileSystem.createDirectory(FileSystem.fullPath(PAGES) + "/out");
		var env = ["HXMUTATE_ACTIVE" => "abc123", "HXMUTATE_WORKER" => "7", "HXMUTATE_RESULTS" => results, "HXMUTATE_COVERAGE" => ""];
		var r = BrowserRun.run(page("asks.html"), 60, env);
		Assert.equals(0, r.code, r.stdout + r.stderr);
		var lines = File.getContent(results).replace("\r", "").split("\n");
		Assert.equals("from the page", lines[0]);
		Assert.contains("search=?hxmutate=abc123", lines);
		Assert.contains("env=200:7", lines);
		Assert.contains("secret=404:", lines);
		Assert.contains("unset=404:", lines);
		Assert.contains("append=200:", lines);
		Assert.contains("other=403:", lines);
		Assert.contains("escape=403:", lines);
		Assert.contains("file=200:served text", lines);
		Assert.isFalse(FileSystem.exists(results + ".other"));
		assertNothingLeft();
	}

	function testNoBrowserOfThatNameIsAnError() {
		var message = try {
			Browser.find("no-such-browser-for-hxmutate");
			null;
		} catch (f:Failure) f.message;
		Assert.notNull(message);
		Assert.stringContains('field "browser" names no-such-browser-for-hxmutate', message);
	}

	/** Chrome leaves links to nothing in its profile folder on Linux (`SingletonLock`): the folder goes all the same. **/
	function testAProfileWithLinksToNothingIsTakenAway() {
		var folder = FileSystem.fullPath(PAGES).replace("\\", "/") + "/out/links/run-1";
		BrowserRun.removeFolder(folder);
		FileSystem.createDirectory(FileSystem.fullPath(PAGES).replace("\\", "/") + "/out/links");
		FileSystem.createDirectory(folder);
		File.saveContent(folder + "/Local State", "{}");
		if (!danglingLink(folder + "/SingletonLock", "host-1234")) {
			Assert.pass("no link to nothing can be made here");
			return;
		}
		BrowserRun.removeFolder(folder);
		Assert.isFalse(FileSystem.exists(folder));
		BrowserRun.removeFolder(FileSystem.fullPath(PAGES).replace("\\", "/") + "/out/links");
	}

	/** Makes a link at `link` to a file that is not there, as a browser leaves in its profile folder on Linux; false where it can't be made. **/
	static function danglingLink(link:String, missing:String):Bool {
		var code = Sys.systemName() == "Windows" ? Sys.command("cmd", ["/c", "mklink", link.split("/").join("\\"), missing.split("/").join("\\")]) : Sys.command("ln", ["-s", missing, link]);
		return code == 0 && !FileSystem.exists(link) && try {
			FileSystem.isDirectory(link);
			false;
		} catch (_:Dynamic) true;
	}
}
