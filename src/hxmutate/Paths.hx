package hxmutate;

using StringTools;

class Paths {
	/** Forward slashes, no trailing slash. **/
	public static function normalize(path:String):String {
		var p = path.replace("\\", "/");
		while (p.length > 1 && p.endsWith("/") && !p.endsWith(":/"))
			p = p.substr(0, p.length - 1);
		return p;
	}

	/** `full` relative to `root`, or null when it isn't under it. Case-insensitive on Windows. **/
	public static function relative(root:String, full:String):Null<String> {
		var r = normalize(root), f = normalize(full);
		var windows = Sys.systemName() == "Windows";
		var rc = windows ? r.toLowerCase() : r;
		var fc = windows ? f.toLowerCase() : f;
		var prefix = rc.endsWith("/") ? rc : rc + "/";
		return fc.startsWith(prefix) ? f.substr(prefix.length) : null;
	}
}
