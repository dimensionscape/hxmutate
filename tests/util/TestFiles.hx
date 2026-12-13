package util;

import hxmutate.Files;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import utest.Assert;

/** `Files.delete` waits out a file that a stopped test program still holds (Windows keeps a file open for another process undeletable). **/
class TestFiles extends utest.Test {
	/** A child process holds the file for 5 s, longer than the old 2 s retry: the delete waits, and the run isn't ended by `can't remove`. **/
	function testAFileAnotherProcessHoldsForAWhileIsDeletedWhenItLetsGo() {
		if (Sys.systemName() != "Windows") {
			Assert.pass("a file that is open can be deleted on this system");
			return;
		}
		var dir = "bin/files";
		if (!FileSystem.exists(dir))
			FileSystem.createDirectory(dir);
		var path = dir + "/results-6.txt";
		File.saveContent(path, "test\tA.a\tpass\n");
		var full = FileSystem.fullPath(path);
		var child = new Process("powershell", [
			"-NoProfile",
			"-Command",
			"$f = [IO.File]::Open('" + full + "', 'Open', 'ReadWrite', 'None'); [Console]::Out.WriteLine('held'); [Console]::Out.Flush(); Start-Sleep -Seconds 5; $f.Close()"
		]);
		Assert.equals("held", child.stdout.readLine());
		var failed:Null<String> = null;
		try
			Files.delete(path)
		catch (e:hxmutate.Failure)
			failed = e.message;
		child.close();
		Assert.isNull(failed);
		Assert.isFalse(FileSystem.exists(path));
	}

	/** A link to nothing, as Chrome leaves in its profile on Linux, is not `exists` and can't be asked `isDirectory`: it goes, with its folder. **/
	function testALinkToNothingIsDeletedWithItsFolder() {
		var dir = "bin/files/links";
		Files.deleteAll(dir);
		FileSystem.createDirectory(dir);
		File.saveContent(dir + "/a.txt", "a");
		if (!danglingLink(dir + "/lock", "nowhere-at-all")) {
			Assert.pass("no link to nothing can be made here");
			return;
		}
		Files.deleteAll(dir);
		Assert.isFalse(FileSystem.exists(dir));
		FileSystem.createDirectory(dir);
		Assert.isTrue(danglingLink(dir + "/lock", "nowhere-at-all"));
		Files.deleteExcept(dir, []);
		Assert.isFalse(FileSystem.exists(dir));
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
