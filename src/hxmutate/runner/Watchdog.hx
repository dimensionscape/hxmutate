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
	folders for `Tree.sweep`) and, from hxmutate, `done`.
**/
class Watchdog {
	static var program:Null<String>;
	static var dir:Null<String>;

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
			var started = Sys.systemName() == "Windows" ? Sys.command('start /b "" neko "$program" --hxmutate-watch $me "$where"') : Sys.command("(trap '' INT HUP; exec neko '" + program + "' --hxmutate-watch " + me + " '" + where + "' </dev/null) &");
			if (started == 0)
				dir = where;
		} catch (_:Dynamic) {}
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
		while (true) {
			if (!FileSystem.exists(where) || FileSystem.exists(where + "/done"))
				break;
			if (!Tree.alive(owner)) {
				if (!FileSystem.exists(where + "/done"))
					stopped(where);
				break;
			}
			Sys.sleep(0.5);
		}
	}

	/** hxmutate ended on its own and left its test runs behind: stops them and says so. **/
	static function stopped(where:String):Void {
		for (name in FileSystem.readDirectory(where)) {
			var pid = Std.parseInt(name);
			if (pid != null)
				Tree.kill(pid, try File.getContent(where + "/" + name).trim() catch (_:Dynamic) "walk");
		}
		var sweep = try File.getContent(where + "/sweep").split("\n").filter(s -> s != "") catch (_:Dynamic) [];
		Tree.sweep(sweep);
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
