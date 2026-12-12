import haxe.Json;
import haxe.crypto.Crc32;
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Reader;
import haxe.zip.Tools;
import haxe.zip.Writer;
import sys.FileSystem;
import sys.io.File;

/**
	Builds the haxelib zip: `run.n` (built here with `haxe run.hxml`), the class path folder from
	`haxelib.json`, `haxelib.json`, `README.md` and `LICENSE`, and nothing else.

	Run it from the folder that holds `haxelib.json`:

	    haxe tools/pack.hxml            writes dist/hxmutate-<version>.zip
	    haxe tools/pack.hxml out.zip    writes out.zip

	Install the result with `haxelib install <zip>`.
**/
class Pack {
	static inline var JSON = "haxelib.json";
	static inline var RUNNER = "run.n";
	static final docs = ["README.md", "LICENSE", "CHANGELOG.md"];

	/** Folders that never ship: if the class path ever pulls one in, packing fails. **/
	static final notShipped = ["tests/", "fixtures/", "tools/", "bin/", "dist/", "reports/", ".checks/", ".phasor/"];

	static function main() {
		try {
			pack(Sys.args());
		} catch (e:String) {
			Sys.stderr().writeString("pack: " + e + "\n");
			Sys.exit(1);
		}
	}

	static function pack(args:Array<String>) {
		if (!FileSystem.exists(JSON))
			throw '$JSON not found in ${Sys.getCwd()}: run this from the folder that holds it';
		var meta:Dynamic = Json.parse(File.getContent(JSON));
		var name:String = meta.name, version:String = meta.version;
		var classPath:String = Reflect.hasField(meta, "classPath") ? meta.classPath : "";
		if (classPath == "" || !FileSystem.exists(classPath) || !FileSystem.isDirectory(classPath))
			throw '$JSON: classPath "$classPath" is not a folder';
		if (classPath == "." || classPath == "./" || StringTools.startsWith(classPath, ".."))
			throw '$JSON: classPath "$classPath" would ship the whole project: use a folder such as "src"';
		for (d in docs)
			if (!FileSystem.exists(d))
				throw '$d is missing: it ships in the zip';

		// No dependencies: a zip that asks haxelib for another library is refused.
		var deps:Dynamic = Reflect.field(meta, "dependencies");
		if (deps != null && Reflect.fields(deps).length > 0)
			throw '$JSON: dependencies must be empty: hxmutate depends on no other library';
		// The version haxelib.json names is the one hxmutate reports (Version.VERSION).
		var versionFile = classPath + "/hxmutate/Version.hx";
		var declared = FileSystem.exists(versionFile) ? File.getContent(versionFile) : "";
		var declaredVersion = new EReg('VERSION = "([^"]*)"', "");
		if (!declaredVersion.match(declared) || declaredVersion.matched(1) != version)
			throw '$JSON: version "$version" is not the VERSION in $versionFile';

		// The changelog's newest section is this version, with its date: "## 0.2.0 - 2026-12-04".
		// The file is stored with CRLF: its \r is dropped, since on Linux `$` won't match before "\r".
		var changelog = File.getContent("CHANGELOG.md").split("\r").join("");
		// A section "## Unreleased" above it holds what is not released yet, and is skipped.
		var newest = new EReg("^## (?!Unreleased$)([^\n]*)$", "m");
		if (!newest.match(changelog) || !new EReg("^" + EReg.escape(version) + " - \\d{4}-\\d{2}-\\d{2}$", "").match(newest.matched(1)))
			throw 'CHANGELOG.md: the newest section must be "## $version - YYYY-MM-DD"';

		// Always rebuild the runner, so the zip can't carry a stale one.
		if (FileSystem.exists(RUNNER))
			FileSystem.deleteFile(RUNNER);
		if (Sys.command("haxe", ["run.hxml"]) != 0 || !FileSystem.exists(RUNNER))
			throw "haxe run.hxml failed";

		var files = [JSON, RUNNER].concat(docs);
		collect(Path.removeTrailingSlashes(classPath), files);

		var entries = new List<Entry>();
		for (f in files) {
			var bytes = File.getBytes(f);
			var entry:Entry = {
				fileName: f,
				fileSize: bytes.length,
				fileTime: FileSystem.stat(f).mtime,
				compressed: false,
				dataSize: bytes.length,
				data: bytes,
				crc32: Crc32.make(bytes),
				extraFields: null
			};
			Tools.compress(entry, 9);
			entries.add(entry);
		}

		var out = args.length > 0 ? args[0] : 'dist/$name-$version.zip';
		var dir = Path.directory(out);
		if (dir != "")
			mkdirs(dir);
		var output = File.write(out, true);
		new Writer(output).write(entries);
		output.close();

		// Read the zip back: it must hold exactly the files meant for it.
		var input = File.read(out, true);
		var found = [for (e in new Reader(input).read()) e];
		input.close();
		for (e in found)
			Sys.println('  ${e.fileName} (${e.fileSize} bytes)');
		if ([for (e in found) e.fileName].join("\n") != files.join("\n"))
			throw "the zip doesn't hold exactly the files it should";
		for (e in found)
			for (bad in notShipped)
				if (StringTools.startsWith(e.fileName, bad))
					throw '${e.fileName} must not ship: it is under $bad';
		Sys.println('$out: ${found.length} files, ${FileSystem.stat(out).size} bytes');
	}

	/** Every file under `dir`, with forward slashes, in a fixed order. **/
	static function collect(dir:String, into:Array<String>) {
		var names = FileSystem.readDirectory(dir);
		names.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		for (n in names) {
			var p = dir + "/" + n;
			if (FileSystem.isDirectory(p))
				collect(p, into);
			else
				into.push(p);
		}
	}

	static function mkdirs(dir:String) {
		if (dir == "" || FileSystem.exists(dir))
			return;
		mkdirs(Path.directory(dir));
		FileSystem.createDirectory(dir);
	}
}
