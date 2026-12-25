package hxmutate.runner;

import haxe.io.Path;
import hxmutate.runner.Plan.Command;
import sys.FileSystem;
import sys.io.File;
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
		For the watchdog: stops the processes that the files in `watch` list (a file's name is the pid, its text the mode),
		everything under them, and what `sweep` stops. A pid may stay listed after its process has ended, and the system
		gives pids out again. So a process that started more than two seconds after its pid was listed is another program,
		and is left alone. Not sooner: the clock for files is coarser than the one for processes, so the file of a test run
		can seem a little older than the run.
	**/
	public static function killListed(watch:String, dirs:Array<String>):Void {
		if (Sys.systemName() == "Windows") {
			File.saveContent(watch + "/folders", programFolders(dirs).join("\n"));
			Sys.putEnv("HXMUTATE_WATCH", watch);
			var args = ["-NoProfile", "-NonInteractive", "-Command", KILL_LISTED];
			// `conhost --headless` gives the command a console of its own, with no window. The one this process has may be
			// gone, and there PowerShell hangs. A Windows too old for it leaves no `stopped`.
			output(conhost(), ["--headless", "powershell"].concat(args));
			if (!FileSystem.exists(watch + "/stopped"))
				output("powershell", args);
			return;
		}
		for (name in FileSystem.readDirectory(watch)) {
			var pid = Std.parseInt(name);
			if (pid == null)
				continue;
			var file = watch + "/" + name;
			var listed = try FileSystem.stat(file).mtime catch (_:Dynamic) continue;
			var age = elapsed(output("ps", ["-o", "etime=", "-p", "" + pid]));
			// Both times are in whole seconds. With no answer it is taken for the one that was listed: its group may still have others in it.
			if (age == null || (Date.now().getTime() - listed.getTime()) / 1000 - age <= 2)
				kill(pid, try File.getContent(file).trim() catch (_:Dynamic) "walk");
		}
		sweep(dirs);
	}

	/**
		What `killListed` runs on Windows, in one command. Processes are taken in the order they started, so a parent
		comes before what it started, and the list is read again until it has nothing new: one of them may have started
		another meanwhile. A child counts only if it started while its parent was running (`Get-Date` is the coarser clock
		too, so its end is taken a second later). `stopped` says it ran to the end.
	**/
	static final KILL_LISTED = [
		"$ErrorActionPreference='SilentlyContinue'",
		"$w=$env:HXMUTATE_WATCH",
		"$listed=@{}",
		"Get-ChildItem -LiteralPath $w | Where-Object { $_.Name -match '^[0-9]+$' } | ForEach-Object { $listed[$_.Name]=$_.LastWriteTime }",
		"$folders=@(Get-Content -LiteralPath ($w+'/folders') -Encoding UTF8 | Where-Object { $_ })",
		"$ended=@()",
		"do { $before=$ended.Count; foreach ($p in (Get-CimInstance Win32_Process | Sort-Object CreationDate)) {"
		+ " $born=$p.CreationDate; $exe=([string]$p.ExecutablePath).Replace('\\','/'); $name=[string]$p.ProcessId;"
		+ " $ours=$listed.ContainsKey($name) -and $born -le $listed[$name].AddSeconds(2);"
		+ " foreach ($f in $folders) { if ($exe.StartsWith($f,[StringComparison]::OrdinalIgnoreCase)) { $ours=$true } };"
		+ " foreach ($e in $ended) { if ($p.ParentProcessId -eq $e.pid -and $born -ge $e.born -and $born -le $e.end) { $ours=$true } };"
		+ " foreach ($e in $ended) { if ($p.ProcessId -eq $e.pid -and $born -eq $e.born) { $ours=$false } };"
		+ " if ($ours) { Stop-Process -Id $p.ProcessId -Force; $ended+=@{pid=$p.ProcessId;born=$born;end=(Get-Date).AddSeconds(1)} }"
		+ " } } while ($ended.Count -gt $before)",
		"Set-Content -LiteralPath ($w+'/stopped') 'ok'"
	].join("; ");

	/** The program that hosts a console; a 32-bit Neko sees the folder it is in as `Sysnative`. **/
	static function conhost():String {
		var path = Sys.getEnv("SystemRoot") + "\\Sysnative\\conhost.exe";
		return FileSystem.exists(path) ? path : "conhost";
	}

	/** The seconds in what `ps` prints for `etime`, `[[days-]hours:]minutes:seconds`; null for anything else. **/
	public static function elapsed(said:String):Null<Int> {
		var time = ~/^(?:(?:([0-9]+)-)?([0-9]+):)?([0-9]+):([0-9]+)$/;
		if (!time.match(said.trim()))
			return null;
		var n = [for (i in 1...5) time.matched(i) == null ? 0 : Std.parseInt(time.matched(i))];
		return ((n[0] * 24 + n[1]) * 60 + n[2]) * 60 + n[3];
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
		var folders = programFolders(dirs);
		if (folders.length == 0)
			return;
		var windows = Sys.systemName() == "Windows";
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

	/** The folders of `dirs` that hold something that could run, as `sweep` compares them. With none there is no need to list the machine's processes. **/
	static function programFolders(dirs:Array<String>):Array<String> {
		var windows = Sys.systemName() == "Windows";
		var folders = [for (d in dirs) if (d != "" && FileSystem.exists(d)) Path.removeTrailingSlashes(FileSystem.fullPath(d)).replace("\\", "/").toLowerCase() + "/"];
		return folders.filter(f -> hasProgram(f, windows, 0));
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
