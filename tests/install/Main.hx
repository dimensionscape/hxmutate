package install;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

using StringTools;

/**
	The install check. It packs the zip, installs it into an empty haxelib repository, and runs a
	fixture through `haxelib run hxmutate`. The repository is local (`haxelib newrepo`), so the
	global one is left as it was. Run it from the folder that holds `haxelib.json`:
	`haxe tests/install.hxml`.
**/
class Main {
	static var failures = 0;

	static function main() {
		var root = Sys.getCwd();
		var version:String = Json.parse(File.getContent(root + "/haxelib.json")).version;
		var bin = root + "/bin";
		var work = bin + "/install";
		if (!FileSystem.exists(bin))
			FileSystem.createDirectory(bin);
		remove(work);
		FileSystem.createDirectory(work);

		var zip = work + "/hxmutate-install.zip";
		check(Sys.command("haxe", ["tools/pack.hxml", zip]) == 0 && FileSystem.exists(zip), "tools/pack.hxml writes the zip");

		var repo = work + "/repo";
		FileSystem.createDirectory(repo);
		Sys.setCwd(repo);
		check(Sys.command("haxelib", ["newrepo"]) == 0, "an empty local haxelib repository");
		check(Sys.command("haxelib", ["install", zip, "--always"]) == 0, "haxelib installs the zip");

		// The project sits under the repository's folder: haxelib finds the local repository from there.
		var project = repo + "/project";
		copy(root + "/fixtures/install/basic", project);
		Sys.setCwd(project);
		var shown = output("haxelib", ["run", "hxmutate", "--version"]);
		check(shown.code == 0 && shown.text.trim() == 'hxmutate $version', 'haxelib run hxmutate --version prints hxmutate $version');
		check(Sys.command("haxelib", ["run", "hxmutate"]) == 0 && FileSystem.exists("reports/mutation.html"), "haxelib run hxmutate writes reports/mutation.html");
		if (FileSystem.exists("reports/mutation.json")) {
			var report:Dynamic = Json.parse(File.getContent("reports/mutation.json"));
			check(report.framework.version == version, 'the report names version $version');
		} else
			check(false, "the report names version");

		Sys.setCwd(root);
		Sys.println(failures == 0 ? "install check passed" : '$failures install check(s) failed');
		Sys.exit(failures == 0 ? 0 : 1);
	}

	static function check(ok:Bool, what:String) {
		Sys.println((ok ? "ok: " : "FAIL: ") + what);
		if (!ok)
			failures++;
	}

	static function output(cmd:String, args:Array<String>) {
		var p = new Process(cmd, args);
		var text = p.stdout.readAll().toString();
		var code = p.exitCode();
		p.close();
		return {code: code, text: text};
	}

	static function remove(path:String) {
		if (!FileSystem.exists(path))
			return;
		if (FileSystem.isDirectory(path)) {
			for (n in FileSystem.readDirectory(path))
				remove(path + "/" + n);
			FileSystem.deleteDirectory(path);
		} else
			FileSystem.deleteFile(path);
	}

	static function copy(from:String, to:String) {
		FileSystem.createDirectory(to);
		for (n in FileSystem.readDirectory(from)) {
			var a = from + "/" + n;
			if (FileSystem.isDirectory(a))
				copy(a, to + "/" + n);
			else
				File.copy(a, to + "/" + n);
		}
	}
}
