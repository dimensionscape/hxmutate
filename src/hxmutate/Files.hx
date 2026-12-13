package hxmutate;

import sys.FileSystem;

/**
	Deletes that wait out a Windows lock: a file a program has just closed can stay locked for a moment
	(a virus scanner reading it), or while a test program that was just stopped is still going down and holds its
	results file. Each delete is tried for up to `WAIT` seconds, then fails as a `Failure` that names
	the path, so the run ends with a message instead of a crash.
**/
class Files {
	/** Deletes the file, if it is there. **/
	public static function delete(path:String):Void {
		retry(path, () -> FileSystem.deleteFile(path));
	}

	/** Deletes the file, or the folder and everything in it, if it is there. **/
	public static function deleteAll(path:String):Void {
		if (nothing(path))
			return;
		if (!FileSystem.isDirectory(path)) {
			delete(path);
			return;
		}
		for (f in FileSystem.readDirectory(path))
			deleteAll(path + "/" + f);
		retry(path, () -> FileSystem.deleteDirectory(path));
	}

	/**
		Deletes the file, or the folder and everything in it, except the folders in `keep` (absolute, as
		`path` is written) and the folders that hold them.
	**/
	public static function deleteExcept(path:String, keep:Array<String>):Void {
		if (nothing(path))
			return;
		var inside = [for (k in keep) if (k == path || k.indexOf(path + "/") == 0) k];
		if (inside.length == 0) {
			deleteAll(path);
			return;
		}
		if (inside.indexOf(path) >= 0)
			return;
		for (f in FileSystem.readDirectory(path))
			deleteExcept(path + "/" + f, keep);
	}

	/**
		Whether nothing is at `path`. A link to nothing (a browser leaves some in its profile folder, on Linux) is not
		`exists` and can't be asked `isDirectory`, but it is there, and its folder can't go while it is: it is deleted.
	**/
	static function nothing(path:String):Bool {
		if (FileSystem.exists(path))
			return false;
		try
			FileSystem.deleteFile(path)
		catch (_:Dynamic) {}
		return true;
	}

	/** How long a delete is tried, in seconds. **/
	public static inline var WAIT = 30.0;

	static function retry(path:String, remove:() -> Void):Void {
		var until = Sys.time() + WAIT;
		var pause = 0.05;
		while (Sys.time() < until) {
			if (!FileSystem.exists(path))
				return;
			try {
				remove();
				return;
			} catch (_:Dynamic) {
				Sys.sleep(pause);
				pause = Math.min(0.5, pause * 1.5);
			}
		}
		if (FileSystem.exists(path))
			try remove() catch (e:Dynamic) throw new Failure('can\'t remove $path: $e');
	}
}
