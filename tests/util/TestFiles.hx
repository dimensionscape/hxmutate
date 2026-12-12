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
}
