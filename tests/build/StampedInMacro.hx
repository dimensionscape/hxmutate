package build;

#if macro
import hxmutate.Reads;
import sys.FileSystem;
import sys.io.File;
#end

/** What `Reads` says in the compiler, where the mutator uses it. **/
class StampedInMacro {
	/** The files of a folder, without hashes, as the compiler sees them. **/
	public static macro function stamps(folder:String) {
		var list = [for (f in FileSystem.readDirectory(folder)) Reads.stamp(folder + "/" + f)];
		return macro $v{list};
	}

	/** Whether a file is as it was read: at once, and after an edit of the same size at once. **/
	public static macro function editedAtOnce() {
		var path = "bin/reads-same-second.txt";
		if (!FileSystem.exists("bin"))
			FileSystem.createDirectory("bin");
		File.saveContent(path, "age >= 18");
		var read = Reads.taken(path);
		var before = Reads.same(read);
		File.saveContent(path, "age >= 17");
		var after = Reads.same(read);
		FileSystem.deleteFile(path);
		return macro $v{[before, after]};
	}
}
