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

using StringTools;

typedef ExecResult = {
	/** Null when the process was stopped for taking too long, or for hanging after an error (`Hung`). **/
	code:Null<Int>,
	/** True when it was stopped at its timeout or as a `Hung` one. **/
	timedOut:Bool,
	stdout:String,
	stderr:String,
	seconds:Float
}

/**
	A process that is stopped when it has printed a line `isError` takes for an error and then printed
	nothing for `seconds`: a build tool that fails and doesn't exit (hxcpp's deadlocks after a C++
	error on Linux). A process that exits by itself is never held up by it.
**/
typedef Hung = {
	seconds:Float,
	isError:String->Bool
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

	/**
		`env` sets environment variables for this process only (an empty value unsets one for it). With `clock` the process is
		also stopped, as at its timeout, when one of its tests runs longer than its own limit.
	**/
	public static function run(cmd:String, args:Array<String>, ?timeout:Float, ?cwd:String, ?env:Map<String, String>, ?hung:Hung, ?clock:TestClock):ExecResult {
		if (clock != null)
			clock.begin(starting);
		var start = Timer.stamp();
		var c = command(cmd, args);
		var how = Tree.wrap(c);
		var p = launch(how.command, cmd, cwd, env);
		var pid = p.getPid();
		Watchdog.add(pid, how.mode);
		var outputs = new Lock();
		var out = "", err = "";
		var finish:Null<() -> Void> = null;
		var watch = hung == null ? null : new Watch(hung.isError);
		if (watch == null) {
			Thread.create(() -> {
				try out = p.stdout.readAll().toString() catch (_:Dynamic) {}
				outputs.release();
			});
			Thread.create(() -> {
				try err = p.stderr.readAll().toString() catch (_:Dynamic) {}
				outputs.release();
			});
		} else {
			var o = new Reader(p.stdout, watch), e = new Reader(p.stderr, watch);
			Thread.create(() -> {
				o.pump();
				outputs.release();
			});
			Thread.create(() -> {
				e.pump();
				outputs.release();
			});
			finish = () -> {
				out = o.text();
				err = e.text();
			};
		}
		var exited = new Lock();
		var code:Null<Int> = null;
		Thread.create(() -> {
			try code = p.exitCode() catch (_:Dynamic) {}
			exited.release();
		});
		var timedOut = false;
		if (watch != null || clock != null) {
			// Looked at four times a second: the process is stopped at its timeout or a test's limit, or when it is hung.
			while (!exited.wait(timeout == null ? 0.25 : Math.max(0.001, Math.min(0.25, start + timeout - Timer.stamp())))) {
				var late = (timeout != null && Timer.stamp() - start >= timeout) || (clock != null && clock.late(starting));
				if (late || (watch != null && watch.silentAfterError(hung.seconds))) {
					timedOut = true;
					stop(p, pid, how.mode, exited, late);
					break;
				}
			}
		} else if (timeout == null) {
			exited.wait();
		} else if (!exited.wait(timeout)) {
			timedOut = true;
			stop(p, pid, how.mode, exited, true);
		}
		Watchdog.remove(pid);
		outputs.wait(10);
		outputs.wait(10);
		if (finish != null)
			finish();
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

	/** Stops a process and everything it started; `sweep` also stops what is left in `sweepDirs`. **/
	static function stop(p:Process, pid:Int, mode:String, exited:Lock, sweep:Bool):Void {
		Tree.kill(pid, mode);
		try p.kill() catch (_:Dynamic) {}
		if (sweep && sweepOnTimeout)
			Tree.sweep(sweepDirs);
		exited.wait(10);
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

/** What a watched process has printed: whether a line was an error, and when it last printed. **/
private class Watch {
	var isError:String->Bool;
	var lock = new Mutex();
	var errored = false;
	var last = Timer.stamp();

	public function new(isError:String->Bool) {
		this.isError = isError;
	}

	/** A line, as the reader finishes it. **/
	public function line(l:String):Void {
		// Under the lock: the check may use regular expressions that are shared.
		lock.acquire();
		if (isError(l))
			errored = true;
		lock.release();
	}

	public function printed():Void {
		lock.acquire();
		last = Timer.stamp();
		lock.release();
	}

	/** Whether an error was printed and then nothing for `seconds`. **/
	public function silentAfterError(seconds:Float):Bool {
		lock.acquire();
		var r = errored && Timer.stamp() - last >= seconds;
		lock.release();
		return r;
	}
}

/** Reads a pipe in pieces, keeping all of it and telling `Watch` each line and that something came. **/
private class Reader {
	var input:haxe.io.Input;
	var watch:Watch;
	var all = new haxe.io.BytesBuffer();
	var lock = new Mutex();
	var rest = "";

	public function new(input:haxe.io.Input, watch:Watch) {
		this.input = input;
		this.watch = watch;
	}

	public function pump():Void {
		var buf = haxe.io.Bytes.alloc(4096);
		try {
			while (true) {
				var n = input.readBytes(buf, 0, buf.length);
				if (n <= 0)
					continue;
				lock.acquire();
				all.addBytes(buf, 0, n);
				lock.release();
				watch.printed();
				var lines = (rest + buf.getString(0, n)).split("\n");
				rest = lines.pop();
				for (l in lines)
					watch.line(l.trim());
			}
		} catch (_:Dynamic) {}
		if (rest != "")
			watch.line(rest.trim());
	}

	public function text():String {
		lock.acquire();
		var s = all.getBytes().toString();
		lock.release();
		return s;
	}
}
