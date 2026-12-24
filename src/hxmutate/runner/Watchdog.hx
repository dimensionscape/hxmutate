package hxmutate.runner;

import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	Stops the test runs when hxmutate itself is stopped. Neko can't catch Ctrl-C: the process just
	ends, and the test runs it started go on. So each run starts a second process, the watchdog,
	that doesn't get Ctrl-C (`start /b` on Windows, `trap '' INT` elsewhere). It waits for hxmutate to end. If
	hxmutate ended without saying it was done, the watchdog stops every test run listed in the
	watch folder, prints how far the run got, and ends. That also covers a crash and a kill.

	The watch folder, in the temp folder, is the only thing the two share: a file per test run
	(named by its pid, holding its mode: see `Tree`), `progress` (`DONE TOTAL`), `sweep` (the
	folders for `Tree.sweep`), on Windows `open` (see `hold`) and, from hxmutate, `done`.
**/
class Watchdog {
	static var program:Null<String>;
	static var dir:Null<String>;
	static var held:Dynamic;

	/** The module to start as the watchdog (`run.n`); the haxelib entry sets it. With none, there is no watchdog. **/
	public static function enable(module:String):Void {
		program = module;
	}

	/** Starts the watchdog for this run. `sweepDirs` are for `Tree.sweep` when it stops a run. **/
	public static function start(sweepDirs:Array<String>):Void {
		Exec.sweepDirs = sweepDirs;
		if (program == null || dir != null)
			return;
		var me = pid();
		var where = temp() + "/hxmutate-watch-" + me;
		try {
			if (FileSystem.exists(where))
				wipe(where);
			FileSystem.createDirectory(where);
			File.saveContent(where + "/sweep", sweepDirs.join("\n"));
			var windows = Sys.systemName() == "Windows";
			if (windows)
				held = hold(where + "/open");
			var started = windows ? Sys.command('start /b "" neko "$program" --hxmutate-watch $me "$where"') : Sys.command("(trap '' INT HUP; exec neko '" + program + "' --hxmutate-watch " + me + " '" + where + "' </dev/null) &");
			if (started == 0) {
				dir = where;
			} else {
				release();
				wipe(where);
			}
		} catch (_:Dynamic) {}
	}

	/**
		Keeps a file open until hxmutate ends, however it ends. Windows deletes no file that is open this way, so the
		watchdog sees that hxmutate has ended when it can delete it. Asking `tasklist` needs a console, and hxmutate's
		may be gone with it. `N`: the test runs don't inherit the file, or it would stay open while one of them runs.
	**/
	static function hold(path:String):Dynamic {
		#if neko
		var open:Dynamic = neko.Lib.load("std", "file_open", 2);
		return try open(neko.NativeString.ofString(path), neko.NativeString.ofString("wbN")) catch (_:Dynamic) null;
		#else
		return null;
		#end
	}

	static function release():Void {
		#if neko
		if (held != null)
			try (neko.Lib.load("std", "file_close", 1) : Dynamic)(held) catch (_:Dynamic) {}
		#end
		held = null;
	}

	/** Lists a test run, so the watchdog can stop it. **/
	public static function add(pid:Int, mode:String):Void {
		if (dir != null)
			try File.saveContent(dir + "/" + pid, mode) catch (_:Dynamic) {}
	}

	public static function remove(pid:Int):Void {
		if (dir != null)
			try FileSystem.deleteFile(dir + "/" + pid) catch (_:Dynamic) {}
	}

	/** How many of the run's mutants have a result. **/
	public static function progress(done:Int, total:Int):Void {
		if (dir != null)
			try File.saveContent(dir + "/progress", '$done $total') catch (_:Dynamic) {}
	}

	/**
		The run is ending by itself: the watchdog has nothing to do. The run takes the watch folder away
		itself, `done` first so that the watchdog never takes it for a run that was stopped; a watchdog
		that finds the folder gone ends.
	**/
	public static function stop():Void {
		if (dir == null)
			return;
		try File.saveContent(dir + "/done", "") catch (_:Dynamic) {}
		release();
		wipe(dir);
		dir = null;
	}

	/** The watchdog's own process: `--hxmutate-watch PID FOLDER`. **/
	public static function main(args:Array<String>):Void {
		var owner = Std.parseInt(args[0]);
		var where = args[1];
		if (owner == null || where == null)
			return;
		try loop(owner, where) catch (_:Dynamic) {}
		wipe(where);
	}

	static function loop(owner:Int, where:String):Void {
		while (!over(where)) {
			if (ended(owner, where)) {
				if (!over(where))
					stopped(where);
				break;
			}
			Sys.sleep(0.5);
		}
	}

	/** hxmutate said it was done: `done` is there, or it is already taking the folder away. **/
	static function over(where:String):Bool {
		return FileSystem.exists(where + "/done") || !FileSystem.exists(where + "/sweep");
	}

	/** Whether hxmutate has ended: the file it holds can be deleted, or, with no such file, the system says so. **/
	static function ended(owner:Int, where:String):Bool {
		var open = where + "/open";
		if (!FileSystem.exists(open))
			return !Tree.alive(owner);
		return try {
			FileSystem.deleteFile(open);
			true;
		} catch (_:Dynamic) false;
	}

	/** hxmutate ended on its own and left its test runs behind: stops them and says so. **/
	static function stopped(where:String):Void {
		var sweep = try File.getContent(where + "/sweep").split("\n").filter(s -> s != "") catch (_:Dynamic) [];
		Tree.killListed(where, sweep);
		var counts = try File.getContent(where + "/progress").trim().split(" ") catch (_:Dynamic) [];
		Sys.println(counts.length == 2 ? 'hxmutate: stopped: ${counts[0]} of ${counts[1]} mutants have results. Run again to continue, or with --fresh to start over.' : "hxmutate: stopped before any mutant was run.");
		Sys.stdout().flush();
	}

	/** Takes the watch folder away, `done` last: a watchdog that sees the folder without it takes the run for a stopped one. **/
	static function wipe(path:String):Void {
		try {
			if (!FileSystem.exists(path))
				return;
			for (f in FileSystem.readDirectory(path))
				if (f != "done")
					try FileSystem.deleteFile(path + "/" + f) catch (_:Dynamic) {}
			try FileSystem.deleteFile(path + "/done") catch (_:Dynamic) {}
			FileSystem.deleteDirectory(path);
		} catch (_:Dynamic) {}
	}

	static function temp():String {
		var t = Sys.getEnv("TEMP");
		if (t == null || t == "")
			t = Sys.getEnv("TMPDIR");
		if (t == null || t == "")
			t = "/tmp";
		return t.replace("\\", "/");
	}

	/** This process's id (Neko only: the call is in its standard library). **/
	static function pid():Int {
		#if neko
		return Std.int((neko.Lib.load("std", "sys_get_pid", 0) : Dynamic)());
		#else
		return 0;
		#end
	}
}
