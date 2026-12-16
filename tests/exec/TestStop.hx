package exec;

import hxmutate.runner.Exec;
import hxmutate.runner.Tree;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import utest.Assert;

using StringTools;

/**
	"No process left behind" and "Stopping" (workers.md): a test run that is stopped takes every
	process it started with it. The programs are built once, into `bin/`.
**/
class TestStop extends FixtureTest {
	static var built = false;

	function setupClass() {
		if (built)
			return;
		compile(["-cp", "tests", "-main", "exec.Hang", "-neko", "bin/exec-hang.n"]);
		compile(["-cp", "src", "-main", "hxmutate.Run", "-neko", "bin/exec-run.n"]);
		built = true;
	}

	static function compile(args:Array<String>) {
		var r = Exec.run("haxe", args);
		if (r.code != 0)
			throw "haxe " + args.join(" ") + ": " + r.stdout + r.stderr;
	}

	/** The pids on the lines of a file as `[[word, pid]]`; no file, no lines. **/
	static function pidLines(path:String):Array<Array<String>> {
		if (!FileSystem.exists(path))
			return [];
		return [for (l in File.getContent(path).split("\n")) if (l.trim() != "") l.trim().split(" ")];
	}

	/** Waits up to `seconds` for the process to be gone. **/
	static function gone(pid:Int, seconds = 5.0):Bool {
		var waited = 0.0;
		while (Tree.alive(pid)) {
			if (waited >= seconds)
				return false;
			Sys.sleep(0.1);
			waited += 0.1;
		}
		return true;
	}

	static function allGone(pids:Array<Array<String>>) {
		Assert.isTrue(pids.length > 0, "the test started its processes");
		for (p in pids)
			Assert.isTrue(gone(Std.parseInt(p[p.length - 1])), "process " + p.join(" ") + " is still running");
	}

	static function remove(path:String) {
		if (FileSystem.exists(path))
			FileSystem.deleteFile(path);
	}

	/** The program stops at the timeout, and so does the program it started. **/
	function testATimeoutStopsTheWholeTree() {
		remove("bin/hang-pids.txt");
		var r = Exec.run("neko", ["bin/exec-hang.n", "parent", "bin/hang-pids.txt"], 1.5);
		Assert.isTrue(r.timedOut);
		Assert.equals(2, pidLines("bin/hang-pids.txt").length);
		allGone(pidLines("bin/hang-pids.txt"));
	}

	/** The `haxe.cmd` case: `cmd` starts the program, and killing `cmd` alone leaves the program running. **/
	function testACmdShimIsStoppedWithWhatItStarted() {
		if (Sys.systemName() != "Windows") {
			Assert.isTrue(true);
			return;
		}
		remove("bin/hang-pids.txt");
		var neko = null;
		for (dir in (Sys.getEnv("PATH") : String).split(";"))
			if (dir != "" && neko == null && FileSystem.exists(dir + "\\neko.exe"))
				neko = dir + "\\neko.exe";
		var shimDir = "bin/exec-shim";
		if (!FileSystem.exists(shimDir))
			FileSystem.createDirectory(shimDir);
		File.saveContent(shimDir + "/hang.cmd", "@echo off\r\n\"" + neko + "\" bin\\exec-hang.n parent bin/hang-pids.txt\r\n");
		var saved = Sys.getEnv("PATH");
		Sys.putEnv("PATH", FileSystem.fullPath(shimDir) + ";" + saved);
		var r = try Exec.run("hang", [], 1.5) catch (e:Dynamic) {
			Sys.putEnv("PATH", saved);
			throw e;
		}
		Sys.putEnv("PATH", saved);
		Assert.isTrue(r.timedOut);
		Assert.equals(2, pidLines("bin/hang-pids.txt").length);
		allGone(pidLines("bin/hang-pids.txt"));
	}

	/** A mutant makes the test wait for ever after it started a child that waits too: after the timeout neither is running. **/
	function testAMutantThatHangsLeavesNothing() {
		remove("fixtures/exec/orphan/out/pids.txt");
		Assert.equals(0, run("exec/orphan"));
		var statuses = [for (m in files(report("exec/orphan"))) m.status];
		Assert.contains("Timeout", statuses);
		allGone(pidLines("fixtures/exec/orphan/out/pids.txt"));
	}

	static function files(r:Dynamic):Array<Dynamic> {
		var all:Array<Dynamic> = [];
		for (f in Reflect.fields(r.files))
			all = all.concat(Reflect.field(r.files, f).mutants);
		return all;
	}

	/**
		Ctrl-C while the test hangs: the test run is stopped, the line says how far hxmutate got, and
		no report is written. On Windows the Ctrl-C comes from a process that joins the console of
		the one running hxmutate, as the keyboard's does; elsewhere it is `kill -INT`. Neko can't
		catch it, so hxmutate itself just ends: the exit status is the system's, and a second
		process, the watchdog, does the rest.
	**/
	function testCtrlCStopsTheRun() {
		var running = [0];
		try {
			ctrlC(running);
		} catch (e:Dynamic) {
			leave(running[0]);
			throw e;
		}
		leave(running[0]);
	}

	/**
		Stops hxmutate and what it started if they are still there, so a test that failed leaves
		nothing running: a run that kept its pipes open would hang the suite.
	**/
	static function leave(pid:Int):Void {
		var mode = Sys.systemName() == "Windows" ? "tree" : "walk";
		if (pid > 0 && Tree.alive(pid))
			Tree.kill(pid, mode);
		for (p in pidLines("fixtures/exec/ctrlc/out/pids.txt")) {
			var n = Std.parseInt(p[p.length - 1]);
			if (n != null && Tree.alive(n))
				Tree.kill(n, mode);
		}
	}

	function ctrlC(running:Array<Int>) {
		var pids = "fixtures/exec/ctrlc/out/pids.txt";
		var out = FileSystem.fullPath("bin") + "/ctrlc-out.txt";
		remove(pids);
		remove(out);
		remove("fixtures/exec/ctrlc/reports/mutation.json");
		var runN = FileSystem.fullPath("bin/exec-run.n");
		var project = FileSystem.fullPath("fixtures/exec/ctrlc");
		var windows = Sys.systemName() == "Windows";
		var temp = FileSystem.fullPath("bin") + "/ctrlc-temp";
		hxmutate.Files.deleteAll(temp);
		FileSystem.createDirectory(temp);
		var started:Int = 0;
		var process:Process = null;
		var text = () -> windows ? (try File.getContent(out) catch (_:Dynamic) "") : "";
		var collected = new StringBuf();
		var finished = new sys.thread.Lock();
		if (windows) {
			// Not Exec.run: hxmutate inherits this process's pipes and keeps them open.
			var ps = new Process("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "tests/exec/start.ps1", runN, project, out, Sys.getCwd(), temp.replace("/", "\\")]);
			ps.exitCode();
			started = Std.parseInt(File.getContent(out + ".pid").trim());
			running[0] = started;
		} else {
			Sys.putEnv("HAXELIB_RUN", "1");
			Sys.putEnv("TMPDIR", temp);
			process = new Process("neko", [runN, project]);
			Sys.putEnv("HAXELIB_RUN", "");
			Sys.putEnv("TMPDIR", "");
			started = process.getPid();
			running[0] = started;
			sys.thread.Thread.create(() -> {
				try collected.add(process.stdout.readAll().toString()) catch (_:Dynamic) {}
				finished.release();
			});
		}
		Assert.notNull(started);
		var waited = 0.0;
		while (!FileSystem.exists(pids) && waited < 120) {
			Sys.sleep(0.2);
			waited += 0.2;
		}
		Assert.isTrue(FileSystem.exists(pids), "the test started its processes");
		Sys.sleep(0.5);
		if (windows)
			Exec.run("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "tests/exec/send.ps1", "" + started]);
		else
			Exec.run("kill", ["-INT", "" + started]);
		var said = ~/hxmutate: stopped: \d+ of \d+ mutants have results\. Run again to continue, or with --fresh to start over\./;
		waited = 0.0;
		var all = "";
		while (waited < 30) {
			if (!windows && finished.wait(0.2) || windows && said.match(all = text()))
				break;
			if (windows) {
				Sys.sleep(0.2);
			}
			waited += 0.2;
		}
		if (!windows)
			all = collected.toString();
		Assert.isTrue(said.match(all), "the output says it stopped: " + all);
		Assert.isTrue(~/hxmutate: \d+ mutants? to run/.match(all), "the run started: " + all);
		Assert.isTrue(gone(started), "hxmutate has ended");
		allGone(pidLines(pids));
		Assert.isFalse(FileSystem.exists("fixtures/exec/ctrlc/reports/mutation.json"), "no report");
		// The watchdog takes its folder away just after it says so.
		waited = 0.0;
		while (FileSystem.readDirectory(temp).length > 0 && waited < 10) {
			Sys.sleep(0.1);
			waited += 0.1;
		}
		Assert.same([], FileSystem.readDirectory(temp), "nothing is left in the temporary folder");
	}
}