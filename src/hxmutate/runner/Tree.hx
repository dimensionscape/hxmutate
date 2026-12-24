package hxmutate.runner;

import haxe.io.Path;
import hxmutate.runner.Plan.Command;
import sys.FileSystem;
import sys.io.Process;

using StringTools;

/**
	Stops a process and everything it started. Neko has no call for it, so this runs commands.
	A process is started in one of three ways, its `mode`:
	- `tree`: Windows. `taskkill /PID n /T /F` follows the parent ids down from the process.
	- `group`: elsewhere, started under `setsid`, so the process leads a group that holds its children.
	- `walk`: elsewhere with no `setsid` (macOS): the parent ids come from `ps`.
**/
class Tree {
	/** What to start in place of `c`, and the mode that stops it. **/
	public static function wrap(c:Command):{command:Command, mode:String} {
		if (Sys.systemName() == "Windows")
			return {command: c, mode: "tree"};
		if (Exec.onPath("setsid", false) != null)
			return {command: {program: "setsid", args: [c.program].concat(c.args)}, mode: "group"};
		return {command: c, mode: "walk"};
	}

	/** Stops the process `pid` and every process under it. **/
	public static function kill(pid:Int, mode:String):Void {
		switch mode {
			case "tree":
				quiet("taskkill", ["/PID", "" + pid, "/T", "/F"]);
			case "group":
				// The processes under it are listed first: once their parents die, they can't be found by parent id.
				// dash, Ubuntu's sh, has no `--` in its `kill`, so the group is `-PID`, and /bin/kill is tried too.
				// A child that started a group of its own is caught by the list.
				var under = below(pid);
				var them = under.length == 0 ? "" : '; kill -KILL ${under.join(" ")} 2>/dev/null';
				quiet("sh", ["-c", 'kill -KILL -$pid 2>/dev/null; /bin/kill -KILL -- -$pid 2>/dev/null; kill -KILL $pid 2>/dev/null$them']);
			default:
				var all = below(pid);
				all.reverse();
				for (p in all)
					quiet("sh", ["-c", 'kill -KILL $p 2>/dev/null']);
				quiet("sh", ["-c", 'kill -KILL $pid 2>/dev/null']);
		}
	}

	/**
		Whether the process `pid` is running (a process that has ended and not been collected isn't). It is running
		unless the system says that it isn't: the command that asks may be stopped before it answers.
	**/
	public static function alive(pid:Int):Bool {
		if (Sys.systemName() == "Windows")
			return !ended(pid, answer("tasklist", ["/FI", "PID eq " + pid, "/NH", "/FO", "CSV"]), true);
		return !ended(pid, answer("ps", ["-o", "stat=", "-p", "" + pid]), false);
	}

	/** Whether what `tasklist` or `ps` answered says that `pid` has ended. `tasklist` prints a line either way; `ps` prints nothing and exits with 1. **/
	public static function ended(pid:Int, said:{code:Null<Int>, out:String}, windows:Bool):Bool {
		var out = said.out.trim();
		if (windows)
			return said.code == 0 && out != "" && out.indexOf('"$pid"') < 0;
		return out == "" ? said.code == 1 : out.startsWith("Z");
	}

	/**
		Stops every process whose program is a file under one of `dirs`: what the test program left
		behind when it started something that isn't under it any more. The test build's output
		folder is the usual one.
	**/
	public static function sweep(dirs:Array<String>):Void {
		var folders = [for (d in dirs) if (d != "" && FileSystem.exists(d)) Path.removeTrailingSlashes(FileSystem.fullPath(d)).replace("\\", "/").toLowerCase() + "/"];
		if (folders.length == 0)
			return;
		var windows = Sys.systemName() == "Windows";
		// Nothing there that could run: no need to list the machine's processes.
		if (!Lambda.exists(folders, f -> hasProgram(f, windows, 0)))
			return;
		var lines = windows ? output("powershell", [
			"-NoProfile",
			"-NonInteractive",
			"-Command",
			"Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath } | ForEach-Object { '' + $_.ProcessId + ' ' + $_.ExecutablePath }"
		]) : output("ps", ["-A", "-o", "pid=,args="]);
		for (line in lines.split("\n")) {
			line = line.trim();
			var space = line.indexOf(" ");
			var pid = space < 0 ? null : Std.parseInt(line.substr(0, space));
			if (pid == null)
				continue;
			var program = line.substr(space + 1).trim().replace("\\", "/").toLowerCase();
			for (f in folders)
				if (program.startsWith(f))
					kill(pid, windows ? "tree" : "walk");
		}
	}

	/** Whether a program (`.exe` on Windows, a file anyone can run elsewhere) is under `folder`. **/
	static function hasProgram(folder:String, windows:Bool, depth:Int):Bool {
		if (depth > 8 || !FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
			return false;
		for (name in FileSystem.readDirectory(folder)) {
			var path = folder + name;
			// A link to nothing (a browser's profile has some, on Linux) can't be asked, and is no program.
			var folder = try FileSystem.isDirectory(path) catch (_:Dynamic) continue;
			if (folder) {
				if (hasProgram(path + "/", windows, depth + 1))
					return true;
			} else if (windows ? name.toLowerCase().endsWith(".exe") : (FileSystem.stat(path).mode & 73) != 0) {
				return true;
			}
		}
		return false;
	}

	/** The processes under `pid`, parents before their children, from `ps`. **/
	static function below(pid:Int):Array<Int> {
		var children = new Map<Int, Array<Int>>();
		for (line in output("ps", ["-A", "-o", "pid=,ppid="]).split("\n")) {
			var parts = line.trim().split(" ").filter(s -> s != "");
			if (parts.length < 2)
				continue;
			var p = Std.parseInt(parts[0]), parent = Std.parseInt(parts[1]);
			if (p == null || parent == null)
				continue;
			if (!children.exists(parent))
				children.set(parent, []);
			children.get(parent).push(p);
		}
		var found:Array<Int> = [];
		var queue = [pid];
		while (queue.length > 0) {
			var next = children.get(queue.shift());
			if (next != null)
				for (c in next) {
					found.push(c);
					queue.push(c);
				}
		}
		return found;
	}

	static function quiet(program:String, args:Array<String>):Void {
		output(program, args);
	}

	/** Runs a short command and returns what it printed; an empty string when it can't start. **/
	static function output(program:String, args:Array<String>):String
		return answer(program, args).out;

	/** The same with its exit status, null when it can't start. **/
	static function answer(program:String, args:Array<String>):{code:Null<Int>, out:String} {
		try {
			var p = new Process(program, args);
			var out = p.stdout.readAll().toString();
			p.stderr.readAll();
			var code = p.exitCode();
			p.close();
			return {code: code, out: out};
		} catch (_:Dynamic) {
			return {code: null, out: ""};
		}
	}
}
