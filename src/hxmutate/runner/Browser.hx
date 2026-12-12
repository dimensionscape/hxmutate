package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.runner.BrowserRun.Page;
import hxmutate.runner.Plan.Command;
import sys.FileSystem;

/**
	The browser a page's tests run in (`targets.md`, "JS in a browser"): the program `browser` in `hxmutate.json`
	names, or Chrome or Edge, whichever is found on the machine, Chrome first. A test run starts it headless on a
	profile folder of its own, and `BrowserRun` serves it the page.
**/
class Browser {
	/** The default folders of Chrome and Edge, in the order they are tried. **/
	static function installed():Array<String> {
		var found = [];
		function under(variable:String, rest:String):Void {
			var base = Sys.getEnv(variable);
			if (base != null && base != "")
				found.push(base.split("\\").join("/") + "/" + rest);
		}
		switch Sys.systemName() {
			case "Windows":
				under("ProgramFiles", "Google/Chrome/Application/chrome.exe");
				under("ProgramFiles(x86)", "Google/Chrome/Application/chrome.exe");
				under("LOCALAPPDATA", "Google/Chrome/Application/chrome.exe");
				under("ProgramFiles(x86)", "Microsoft/Edge/Application/msedge.exe");
				under("ProgramFiles", "Microsoft/Edge/Application/msedge.exe");
			case "Mac":
				found.push("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome");
				found.push("/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge");
			default:
		}
		return found;
	}

	/** The names looked up on the PATH when no default folder has one. **/
	static final names = ["google-chrome", "google-chrome-stable", "chrome", "chromium", "chromium-browser", "microsoft-edge", "microsoft-edge-stable", "msedge"];

	/** The browser's program: `configured` when it names one, else the first Chrome or Edge found. A Failure says what to do when there is none. **/
	public static function find(configured:Null<String>):String {
		if (configured != null) {
			// Resolves a name on the PATH and checks a path; a program that is not there is a Failure.
			try {
				Exec.command(configured, []);
				return configured;
			} catch (f:Failure) {
				throw new Failure('${Config.FILE}: field "browser" names ${configured}, and ${f.message.indexOf("not on the PATH") >= 0 ? "it is not on the PATH" : "no such file"}');
			}
		}
		for (path in installed())
			if (FileSystem.exists(path) && !FileSystem.isDirectory(path))
				return path;
		var windows = Sys.systemName() == "Windows";
		for (name in names) {
			var found = Exec.onPath(name, windows);
			if (found != null)
				return found;
		}
		throw new Failure('a browser build runs its tests in Chrome or Edge, and neither is installed here: install one, or name its program in "browser" in ${Config.FILE}');
	}

	/** The test run that opens `file` of `folder` in the browser (see `BrowserRun`); `profiles` is where each run's profile folder goes. **/
	public static function command(configured:Null<String>, folder:String, profiles:String, file = "index.html"):Command {
		var program = find(configured);
		return {program: program, args: [], page: {folder: folder, file: file, browser: program, profiles: profiles}};
	}
}
