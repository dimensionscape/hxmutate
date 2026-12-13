package exec;

import hxmutate.runner.Tree;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/** `Tree.sweep` looks through a folder for programs. A browser's profile folder, which the working folder holds, has links to nothing in it on Linux. **/
class TestSweep extends utest.Test {
	function testALinkToNothingInASweptFolderIsNotAnError() {
		var dir = "bin/sweep";
		hxmutate.Files.deleteAll(dir);
		FileSystem.createDirectory(dir);
		File.saveContent(dir + "/data.txt", "x");
		if (!danglingLink(dir + "/SingletonLock", "host-1234")) {
			Assert.pass("no link to nothing can be made here");
			return;
		}
		var failed:Null<String> = null;
		try
			Tree.sweep([dir])
		catch (e:Dynamic)
			failed = Std.string(e);
		Assert.isNull(failed);
		hxmutate.Files.deleteAll(dir);
	}

	/** Makes a link at `link` to a file that is not there, as a browser leaves in its profile folder on Linux; false where it can't be made. **/
	static function danglingLink(link:String, missing:String):Bool {
		var code = Sys.systemName() == "Windows" ? Sys.command("cmd", ["/c", "mklink", link.split("/").join("\\"), missing.split("/").join("\\")]) : Sys.command("ln", ["-s", missing, link]);
		return code == 0 && !FileSystem.exists(link) && try {
			FileSystem.isDirectory(link);
			false;
		} catch (_:Dynamic) true;
	}
}
