package hxmutate.runner;

import haxe.Timer;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.Process;
import sys.thread.Lock;
import sys.thread.Mutex;
import sys.thread.Thread;
import hxmutate.Failure;
import hxmutate.runner.Plan.Command;

typedef ExecResult = {
	/** Null when the process was stopped for taking too long. **/
	code:Null<Int>,
	timedOut:Bool,
	stdout:String,
	stderr:String,
	seconds:Float
}

/**
	Runs a process to the end, or stops it, and every process it started, after `timeout` seconds. Its output is read on threads
	so a full pipe can't stall it. This needs a target whose threads can wait on a process while
	another thread times out: Neko, not Haxe's interpreter.
**/
class Exec {
	/** Folders whose programs are stopped with a run that is stopped (see `Tree.sweep`). **/
	public static var sweepDirs:Array<String> = [];

	/** Whether a run stopped at its timeout also sweeps `sweepDirs`. Off while several runs share them: the sweep would stop the others. **/
	public static var sweepOnTimeout = true;

	/** Held while a process starts: the folder and the environment it takes are the whole process's. **/
	static final starting = new Mutex();

	/** `env` sets environment variables for this process only (an empty value unsets one for it). **/
	public static function run(cmd:String, args:Array<String>, ?timeout:Float, ?cwd:String, ?env:Map<String, String>):ExecResult {
		var start = Timer.stamp();
		var c = command(cmd, args);
		var how = Tree.wrap(c);
		var p = launch(how.command, cmd, cwd, env);
		var pid = p.getPid();
		Watchdog.add(pid, how.mode);
		var outputs = new Lock();
		var out = "", err = "";
		Thread.create(() -> {
			try out = p.stdout.readAll().toString() catch (_:Dynamic) {}
			outputs.release();
		});
		Thread.create(() -> {
			try err = p.stderr.readAll().toString() catch (_:Dynamic) {}
			outputs.release();
		});
		var exited = new Lock();
		var code:Null<Int> = null;
		Thread.create(() -> {
			try code = p.exitCode() catch (_:Dynamic) {}
			exited.release();
		});
		var timedOut = false;
		if (timeout == null) {
			exited.wait();
		} else if (!exited.wait(timeout)) {
			timedOut = true;
			Tree.kill(pid, how.mode);
			try p.kill() catch (_:Dynamic) {}
			if (sweepOnTimeout)
				Tree.sweep(sweepDirs);
			exited.wait(10);
		}
		Watchdog.remove(pid);
		outputs.wait(10);
		outputs.wait(10);
		var seconds = Timer.stamp() - start;
		try p.close() catch (_:Dynamic) {}
		return {
			code: timedOut ? null : code,
			timedOut: timedOut,
			stdout: out,
			stderr: err,
			seconds: seconds
		};
	}

	/**
		Starts the process; with `cwd` it starts in that folder, and with `env` with those variables
		(a process takes the folder and the environment it is started in). Both are the whole
		process's, so they are set, the process started and both put back while `starting` is held.
	**/
	static function launch(c:Command, cmd:String, cwd:Null<String>, env:Null<Map<String, String>>):Process {
		starting.acquire();
		var before = cwd == null ? null : Sys.getCwd();
		var saved = new Map<String, String>();
		if (env != null)
			for (k => v in env) {
				var old = Sys.getEnv(k);
				saved.set(k, old == null ? "" : old);
				Sys.putEnv(k, v);
			}
		function restore() {
			if (before != null)
				Sys.setCwd(before);
			for (k => v in saved)
				Sys.putEnv(k, v);
			starting.release();
		}
		try {
			if (cwd != null)
				Sys.setCwd(cwd);
			var p = new Process(c.program, c.args);
			restore();
			return p;
		} catch (e:Dynamic) {
			restore();
			throw new Failure('can\'t start $cmd: $e');
		}
	}

	/**
		The program to start for `cmd`, found the way the shell finds it, so a program that isn't
		there is a Failure that names it on every OS (on Linux the process call would fork and the
		child would just exit non-zero). A name with a folder in it is a path and must be a file; on
		Windows `path.exe` is also tried, as the process call does. A bare name is looked up in each
		folder of the PATH: on Windows with each program extension of PATHEXT, elsewhere as a plain
		file. On Windows a `.cmd` or `.bat` is started through `cmd /c`, as the shell does, since the
		process call starts only programs: lix's and npm's `haxe` are these.
	**/
	public static function command(cmd:String, args:Array<String>):Command {
		var windows = Sys.systemName() == "Windows";
		if (cmd.indexOf("\\") >= 0 || cmd.indexOf("/") >= 0) {
			if (isFile(cmd) || (windows && isFile(cmd + ".exe")))
				return {program: cmd, args: args};
			throw notFound(cmd, "no such file");
		}
		var found = onPath(cmd, windows);
		if (found == null)
			throw notFound(cmd, "not on the PATH");
		if (windows && endsWithAny(found.toLowerCase(), [".cmd", ".bat"]))
			return {program: "cmd", args: ["/c", cmd].concat(args)};
		return {program: cmd, args: args};
	}

	/** The file that `cmd` names in a folder of the PATH, or null. **/
	public static function onPath(cmd:String, windows:Bool):Null<String> {
		var path = Sys.getEnv("PATH");
		if (path == null)
			return null;
		// A name that already ends in a program extension is looked up as it is.
		var suffixes = [""];
		if (windows && !endsWithAny(cmd.toLowerCase(), runnableSuffixes()))
			suffixes = runnableSuffixes();
		for (dir in path.split(windows ? ";" : ":")) {
			if (dir == "" && windows)
				continue;
			var where = dir == "" ? "." : dir;
			for (suffix in suffixes) {
				var file = Path.join([where, cmd + suffix]);
				if (isFile(file))
					return file;
			}
		}
		return null;
	}

	/** The PATHEXT extensions that name a program the process call or `cmd /c` can start. **/
	static function runnableSuffixes():Array<String> {
		var pathExt = Sys.getEnv("PATHEXT");
		var suffixes = [];
		for (ext in (pathExt == null ? ".COM;.EXE;.BAT;.CMD" : pathExt).split(";"))
			if ([".com", ".exe", ".bat", ".cmd"].indexOf(ext.toLowerCase()) >= 0)
				suffixes.push(ext);
		return suffixes.length > 0 ? suffixes : [".COM", ".EXE", ".BAT", ".CMD"];
	}

	static function endsWithAny(name:String, suffixes:Array<String>):Bool {
		for (suffix in suffixes)
			if (StringTools.endsWith(name, suffix.toLowerCase()))
				return true;
		return false;
	}

	static function isFile(path:String):Bool {
		return FileSystem.exists(path) && !FileSystem.isDirectory(path);
	}

	static function notFound(cmd:String, why:String):Failure {
		return new Failure('can\'t start $cmd: $why');
	}
}
