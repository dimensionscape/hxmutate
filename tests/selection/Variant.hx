package selection;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

/** A copy of a fixture with other settings in its `hxmutate.json`, under `fixtures/selection/out/` (ignored by git). **/
class Variant {
	/** `fixtures/FIXTURE` copied to `fixtures/selection/out/NAME`, its settings with `extra`'s fields over them. Returns the name under `fixtures/`. **/
	public static function make(fixture:String, name:String, extra:Dynamic):String {
		var to = "fixtures/selection/out/" + name;
		if (FileSystem.exists(to))
			remove(to);
		copy("fixtures/" + fixture, to);
		var settings:Dynamic = Json.parse(File.getContent(to + "/hxmutate.json"));
		for (f in Reflect.fields(extra))
			Reflect.setField(settings, f, Reflect.field(extra, f));
		File.saveContent(to + "/hxmutate.json", Json.stringify(settings));
		return "selection/out/" + name;
	}

	static function copy(from:String, to:String):Void {
		FileSystem.createDirectory(to);
		for (f in FileSystem.readDirectory(from)) {
			if (["out", "reports", "bin", ".hxmutate"].indexOf(f) >= 0)
				continue;
			if (FileSystem.isDirectory(from + "/" + f))
				copy(from + "/" + f, to + "/" + f);
			else
				File.copy(from + "/" + f, to + "/" + f);
		}
	}

	static function remove(path:String):Void {
		for (f in FileSystem.readDirectory(path)) {
			if (FileSystem.isDirectory(path + "/" + f))
				remove(path + "/" + f);
			else
				FileSystem.deleteFile(path + "/" + f);
		}
		FileSystem.deleteDirectory(path);
	}

	/** The statuses of a report, `ID => STATUS`, and its file's mutants in order as `STATUS` lines. **/
	public static function statuses(report:Dynamic):Map<String, String> {
		var out = new Map<String, String>();
		for (file in Reflect.fields(report.files)) {
			var mutants:Array<Dynamic> = Reflect.field(report.files, file).mutants;
			for (m in mutants)
				out.set(m.id, m.status);
		}
		return out;
	}
}
