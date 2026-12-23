import sys.FileSystem;

/** What a run leaves in a working folder: the kept build (`kept/`, see `hxmutate.md`, "Targets", and beside it `build/` for a Lime build) and nothing else. **/
class Left {
	/** True when `path` isn't there, or holds nothing but kept builds. **/
	public static function nothing(path:String):Bool {
		if (!FileSystem.exists(path))
			return true;
		if (!FileSystem.isDirectory(path))
			return false;
		var lime = FileSystem.exists(path + "/kept/kept.json");
		for (f in FileSystem.readDirectory(path))
			if (f != "kept" && !(f == "build" && lime) && !nothing(path + "/" + f))
				return false;
		return true;
	}
}
