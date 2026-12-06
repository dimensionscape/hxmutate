import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

class Server {
	public static function ready():Bool {
		return true;
	}

	/** Ready: returns. Not ready: starts a child that loops, notes both pids in `pids`, and waits for ever. **/
	public static function start(program:String, self:Int, pids:String):Void {
		if (ready())
			return;
		var child = new Process("neko", [program, "child"]);
		if (!FileSystem.exists("out"))
			FileSystem.createDirectory("out");
		var f = File.append(pids);
		f.writeString(self + " " + child.getPid() + "\n");
		f.close();
		while (true)
			Sys.sleep(0.05);
	}
}