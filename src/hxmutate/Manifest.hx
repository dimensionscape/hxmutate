package hxmutate;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

/** One mutant, as the mutator lists it for the runner. See `docs/formats.md`. **/
typedef ManifestEntry = {
	/** The mutant's name in the report and in `HXMUTATE_ACTIVE`. **/
	id:String,
	/** `FILE|START|END|MUTATOR|N`: names the mutant in compiler errors and in the settings' `exclude`. **/
	key:String,
	/** Relative to the project folder, with forward slashes. **/
	file:String,
	mutatorName:String,
	replacement:String,
	location:{start:{line:Int, column:Int}, end:{line:Int, column:Int}},
	/** True when the settings left it out: it is reported as `CompileError`. **/
	excluded:Bool
}

/** The manifest: every mutant in the build, in the order they are run and reported. **/
class Manifest {
	public static function write(path:String, mutants:Array<ManifestEntry>):Void {
		File.saveContent(path, Json.stringify({mutants: mutants}, null, "  "));
	}

	/** The mutants, or null when the mutator wrote no manifest. **/
	public static function read(path:String):Null<Array<ManifestEntry>> {
		if (!FileSystem.exists(path))
			return null;
		return Json.parse(File.getContent(path)).mutants;
	}

	public static function delete(path:String):Void {
		if (FileSystem.exists(path))
			FileSystem.deleteFile(path);
	}
}
