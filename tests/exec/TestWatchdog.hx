package exec;

import hxmutate.runner.Exec;
import hxmutate.runner.Tree;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import utest.Assert;

using StringTools;

/**
	The second process that stops the test runs when hxmutate is stopped ("Stopping" and "No process
	left behind", workers.md): it ends what hxmutate started and nothing else, and it needs no console.
**/
class TestWatchdog extends FixtureTest {
	static var built = false;

	function setupClass() {
		if (built)
			return;
		for (args in [["-cp", "tests", "-main", "exec.Hang", "-neko", "bin/exec-hang.n"], ["-cp", "src", "-main", "hxmutate.Run", "-neko", "bin/exec-watch-run.n"]]) {
			var r = Exec.run("haxe", args);
			if (r.code != 0)
				throw "haxe " + args.join(" ") + ": " + r.stdout + r.stderr;
		}
		built = true;
	}

	/** Waits up to `seconds` for `done`. **/
	static function wait(seconds:Float, done:() -> Bool):Bool {
		var end = Sys.time() + seconds;
		while (!done()) {
			if (Sys.time() >= end)
				return false;
			Sys.sleep(0.2);
		}
		return true;
	}

	/** Starts `Hang` and returns its pid and how to stop it. **/
	static function hang():{process:Process, pid:Int, mode:String} {
		var how = Tree.wrap({program: "neko", args: ["bin/exec-hang.n", "child", "bin/watch-pids.txt"]});
		var p = new Process(how.command.program, how.command.args);
		return {process: p, pid: p.getPid(), mode: how.mode};
	}

	/**
		A number stays listed when its file couldn't be taken away, and the system gives the number to another
		program later. Here that program started four seconds after its number was listed. The test run's own file is a
		few milliseconds older than the run: the clock for files is coarser than the one for processes, so a file
		written just after a process started can seem older than it.
	**/
	function testAProgramThatGotAListedNumberLaterIsLeftAlone() {
		var watch = FileSystem.fullPath("bin") + "/watch-reused";
		hxmutate.Files.deleteAll(watch);
		FileSystem.createDirectory(watch);
		File.saveContent(watch + "/sweep", "");
		File.saveContent(watch + "/progress", "3 10");
		File.saveContent(watch + "/listed", Sys.systemName() == "Windows" ? "tree" : "walk");
		Sys.sleep(4);
		var other = hang();
		FileSystem.rename(watch + "/listed", watch + "/" + other.pid);
		File.saveContent(watch + "/just", other.mode);
		var ours = hang();
		FileSystem.rename(watch + "/just", watch + "/" + ours.pid);
		var gone = new Process("haxe", ["-version"]);
		var owner = gone.getPid();
		gone.exitCode();
		gone.close();
		var r = Exec.run("neko", ["bin/exec-watch-run.n", "--hxmutate-watch", "" + owner, watch], 60);
		Assert.isFalse(r.timedOut);
		Assert.isTrue(r.stdout.indexOf("hxmutate: stopped: 3 of 10 mutants have results.") >= 0, r.stdout + r.stderr);
		Assert.isTrue(wait(15, () -> !Tree.alive(ours.pid)), "the test run is stopped");
		Assert.isTrue(Tree.alive(other.pid), "the program that has a listed number now is still running");
		Assert.isFalse(FileSystem.exists(watch));
		for (h in [other, ours]) {
			if (Tree.alive(h.pid))
				Tree.kill(h.pid, h.mode);
			h.process.close();
		}
	}

	/** `ps` gives a process's age as days, hours, minutes and seconds, without the parts at the front that are zero. **/
	function testTheAgeThatPsPrints() {
		Assert.equals(7, Tree.elapsed("      00:07\n"));
		Assert.equals(754, Tree.elapsed("12:34"));
		Assert.equals(3 * 3600 + 25 * 60 + 45, Tree.elapsed("03:25:45"));
		Assert.equals(2 * 86400 + 3 * 3600 + 25 * 60 + 45, Tree.elapsed(" 2-03:25:45\n"));
		for (s in ["", "etime", "12"])
			Assert.isNull(Tree.elapsed(s));
	}

	/**
		Windows: the console hxmutate runs in is gone, as when the tool that started it ends the whole tree. A program
		can't be started in such a console, so the watchdog must do without one: it still ends the test runs, and itself.
	**/
	function testTheTestRunsAreStoppedWhenTheConsoleIsGone() {
		if (Sys.systemName() != "Windows") {
			Assert.pass("only Windows has a console that can go away");
			return;
		}
		var pids = "fixtures/exec/ctrlc/out/pids.txt";
		var bin = FileSystem.fullPath("bin");
		var out = bin + "/watch-out.txt";
		var temp = bin + "/watch-temp";
		for (f in [pids, out, out + ".pid"])
			if (FileSystem.exists(f))
				FileSystem.deleteFile(f);
		hxmutate.Files.deleteAll(temp);
		FileSystem.createDirectory(temp);
		var ps = new Process("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "tests/exec/start.ps1", bin + "/exec-watch-run.n", FileSystem.fullPath("fixtures/exec/ctrlc"), out, Sys.getCwd(), temp.replace("/", "\\")]);
		ps.exitCode();
		var started = Std.parseInt(File.getContent(out + ".pid").trim());
		// A line has the test program's pid and that of the program it started.
		var children = () -> FileSystem.exists(pids) ? [for (n in ~/\s+/g.split(File.getContent(pids).trim())) if (n != "") Std.parseInt(n)] : [];
		Assert.isTrue(wait(120, () -> children().length > 1), "the test started its processes");
		// The console's host first, then hxmutate alone: its test run is left running.
		Exec.run("powershell", ["-NoProfile", "-Command", 'Get-CimInstance Win32_Process -Filter "ParentProcessId=$started AND Name=\'conhost.exe\'" | ForEach-Object { Stop-Process -Id $$_.ProcessId -Force }; Stop-Process -Id $started -Force']);
		Assert.isTrue(wait(15, () -> !Tree.alive(started)), "hxmutate has ended");
		Assert.isTrue(wait(40, () -> !Lambda.exists(children(), Tree.alive)), "the test run is stopped");
		Assert.isTrue(wait(10, () -> File.getContent(out).indexOf("hxmutate: stopped: ") >= 0), "the output says it stopped");
		Assert.isTrue(wait(10, () -> FileSystem.readDirectory(temp).length == 0), "the watchdog has ended: " + FileSystem.readDirectory(temp));
		// What a failed test would leave running: the test run, and a watchdog that `done` ends.
		for (pid in children())
			if (Tree.alive(pid))
				Tree.kill(pid, "tree");
		for (d in FileSystem.readDirectory(temp))
			if (d.startsWith("hxmutate-watch-"))
				File.saveContent(temp + "/" + d + "/done", "");
	}
}
