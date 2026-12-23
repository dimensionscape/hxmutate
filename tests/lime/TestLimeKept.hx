package lime;

import hxmutate.Files;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Config;
import hxmutate.runner.Exec;
import hxmutate.runner.LimeInputs;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	A Lime build kept between runs (`hxmutate.md`, "Targets"): used again when nothing it was made from has changed, and
	what a Lime build is made from is more than what the compiler reads (`LimeInputs`). The tests of `LimeInputs` that
	read project files need no Lime; the others need it installed, as `TestLimeRoute` does.
**/
class TestLimeKept extends utest.Test {
	static inline var SCRATCH = "bin/lime-kept";
	static inline var USING = "hxmutate: using the last build: nothing it was made from has changed";
	static inline var BUILDING = "hxmutate: building the tests";

	var out:Array<String>;
	var err:Array<String>;
	var project:String;

	function setup() {
		Files.deleteAll(SCRATCH);
		FileSystem.createDirectory(SCRATCH);
		project = full(SCRATCH);
	}

	function teardown() {
		Files.deleteAll(SCRATCH);
	}

	// ---- whole runs

	/** One full run, on the kept build; the steps that only have to show whether a build is made use `--list`, which runs no test. **/
	@:timeout(200000)
	function testTheNextRunUsesTheBuildUntilSomethingChanges() {
		if (!haveLime())
			return;
		copyProject();
		var bin = project + "/.hxmutate/build/neko/bin";
		var program = bin + "/" + (Sys.systemName() == "Windows" ? "CalcTests.exe" : "CalcTests");
		Assert.equals(0, go({list: true}), err.join("\n"));
		Assert.isTrue(FileSystem.exists(program), "the build is kept: " + program);
		if (!FileSystem.exists(program))
			return;
		var made = stampOf(program);
		// What a test run leaves beside the program is not part of the build: the next run starts without it.
		File.saveContent(bin + "/left-by-a-test.txt", "x");

		Assert.equals(0, go(), err.join("\n"));
		Assert.contains(USING, out);
		Assert.notContains(BUILDING, out);
		Assert.equals(made, stampOf(program));
		Assert.isFalse(FileSystem.exists(bin + "/left-by-a-test.txt"));
		// The same as a build made for the run gives (`TestLimeRoute`).
		Assert.equals("hxmutate: 17 mutants, 8 killed, 0 timeout, 2 survived, 5 no coverage, 2 compile errors", out[out.length - 3]);
		Assert.isTrue(Left.nothing(project + "/.hxmutate"));

		// An edit to a test.
		var test = project + "/test/CalcTest.hx";
		File.saveContent(test, File.getContent(test) + "\n// edited\n");
		Assert.equals(0, go({list: true}), err.join("\n"));
		Assert.notEquals(made, stampOf(program));

		// A file of the build that is not as hxmutate left it.
		var asset = bin + "/assets/a.txt";
		File.saveContent(asset, "something else");
		Assert.equals(0, go({list: true}), err.join("\n"));
		Assert.equals("plain", File.getContent(asset));
	}

	// ---- what a build is made from: `lime update`, no compile

	@:timeout(100000)
	function testWhatLimeMakesOfTheProjectIsPartOfTheBuild() {
		if (!haveLime())
			return;
		copyProject();
		var was = digest();
		Assert.notNull(was);
		Assert.equals(was, digest(), "the same project gives the same answer");
		Assert.isFalse(FileSystem.exists(project + "/.hxmutate/update"), "what was made to look is gone");

		function changes(what:String, edit:() -> Void) {
			edit();
			var now = digest();
			Assert.notNull(now, what);
			Assert.notEquals(was, now, what);
			was = now;
		}
		changes("an asset", () -> File.saveContent(project + "/assets/a.txt", "PLAIN"));
		changes("an embedded asset", () -> File.saveContent(project + "/embedded/b.txt", "EMBEDDED"));
		changes("a new asset", () -> File.saveContent(project + "/assets/c.txt", "new"));
		changes("a resource file", () -> File.saveContent(project + "/resource.txt", "RESOURCE"));
		changes("a native library", () -> File.saveContent(project + "/mylib/ndll/Windows64/my.ndll", "two, longer"));
		changes("the project file", () -> {
			var xml = project + "/project.xml";
			File.saveContent(xml, File.getContent(xml).replace("</project>", '<haxedef name="more" /></project>'));
		});
	}

	@:timeout(60000)
	function testAProjectLimeCantReadIsNotKept() {
		if (!haveLime())
			return;
		copyProject();
		File.saveContent(project + "/project.xml", "<project><haxelib name=\"no-such-library-of-hxmutate\" /></project>");
		Assert.isNull(digest());
	}

	// ---- the project files, with no Lime

	function testAProjectsFilesAreItsOwnAndTheOnesTheyName() {
		write("project.xml", '<project><include path="more/extra.xml" /><icon path="icon.svg" /><template path="tpl" /><source path="src" /></project>');
		write("more/extra.xml", '<extension><dependency path="native.dll" /></extension>');
		write("more/native.dll", "dll");
		write("icon.svg", "<svg/>");
		write("tpl/html5/output.js", "js");
		write("src/Main.hx", "");
		var found = LimeInputs.projectFiles(project + "/project.xml", project);
		Assert.same(["icon.svg", "more/extra.xml", "more/native.dll", "project.xml", "tpl/html5/output.js"], relative(found));
	}

	function testACommandOfTheProjectsOwnIsNotKept() {
		for (tag in ['<prebuild command="gen" />', '<postbuild haxe="Gen" />', '<module name="m" source="src" />']) {
			write("project.xml", '<project>$tag</project>');
			Assert.isNull(LimeInputs.projectFiles(project + "/project.xml", project), tag);
			// In a file the project includes, too.
			write("project.xml", '<project><include path="inc.xml" /></project>');
			write("inc.xml", '<extension>$tag</extension>');
			Assert.isNull(LimeInputs.projectFiles(project + "/project.xml", project), tag);
			// In a comment it is no command.
			write("project.xml", '<project><!-- $tag --></project>');
			Assert.notNull(LimeInputs.projectFiles(project + "/project.xml", project), tag);
		}
		write("project.hxp", "class Project extends HXProject { function new() { super(); preBuildCallbacks.push(null); } }");
		Assert.isNull(LimeInputs.projectFiles(project + "/project.hxp", project));
	}

	function testAPathThatOnlyLimeCanWorkOutIsNotKept() {
		write("project.xml", '<project><include path="$${WHERE}/extra.xml" /></project>');
		Assert.isNull(LimeInputs.projectFiles(project + "/project.xml", project));
		// One that `lime update` answers for is fine: the class path is in the hxml it writes.
		write("project.xml", '<project><source path="$${WHERE}/src" /></project>');
		Assert.notNull(LimeInputs.projectFiles(project + "/project.xml", project));
	}

	function testTheProjectFileIsTheOneLimeChooses() {
		write("project.xml", "<project/>");
		Assert.equals(project + "/project.xml", LimeInputs.projectFile(null, project));
		write("project.hxp", "");
		Assert.equals(project + "/project.hxp", LimeInputs.projectFile(null, project));
		write("sub/project.lime", "<project/>");
		Assert.equals(project + "/sub/project.lime", LimeInputs.projectFile("sub", project));
		Assert.equals(project + "/sub/project.lime", LimeInputs.projectFile("sub/project.lime", project));
		// A folder where Lime would go by other names: hxmutate doesn't guess.
		write("other/app.xml", "<project/>");
		Assert.isNull(LimeInputs.projectFile("other", project));
		Assert.isNull(LimeInputs.projectFile("missing.xml", project));
	}

	// ---- helpers

	static function full(path:String):String
		return hxmutate.Paths.normalize(FileSystem.fullPath(path));

	/** The fixture `lime/basic` with an asset, an embedded asset, a `-resource` and a library folder that has a native library. **/
	function copyProject():Void {
		for (f in ["project.xml", "hxmutate.json"])
			File.copy("fixtures/lime/basic/" + f, project + "/" + f);
		for (d in ["src", "test"]) {
			FileSystem.createDirectory(project + "/" + d);
			for (f in FileSystem.readDirectory("fixtures/lime/basic/" + d))
				File.copy("fixtures/lime/basic/" + d + "/" + f, project + "/" + d + "/" + f);
		}
		write("assets/a.txt", "plain");
		write("embedded/b.txt", "embedded");
		write("resource.txt", "resource");
		write("mylib/haxelib.json", '{"name": "mylib"}');
		write("mylib/src/MyLib.hx", "class MyLib {}");
		write("mylib/ndll/Windows64/my.ndll", "one");
		var xml = File.getContent(project + "/project.xml");
		File.saveContent(project + "/project.xml", xml.replace("</project>", '	<assets path="assets" rename="assets" />
	<assets path="embedded/b.txt" rename="embedded/b.txt" embed="true" />
	<haxeflag name="-resource" value="resource.txt@res" />
	<source path="mylib/src" />
</project>'));
	}

	function digest():Null<String> {
		var cfg = Config.load(project);
		return LimeInputs.digest(cfg, project, project + "/.hxmutate");
	}

	function relative(files:Array<String>):Array<String> {
		var list = [for (f in files) f.startsWith(project + "/") ? f.substr(project.length + 1) : f];
		list.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return list;
	}

	function write(path:String, text:String):Void {
		var full = project + "/" + path;
		var dir = haxe.io.Path.directory(full);
		if (!FileSystem.exists(dir))
			FileSystem.createDirectory(dir);
		File.saveContent(full, text);
	}

	function go(?o:Options):Int {
		out = [];
		err = [];
		var cwd = Sys.getCwd();
		var status = Runner.run(project, cwd, s -> out.push(s), s -> err.push(s), o == null ? {} : o);
		Sys.setCwd(cwd);
		return status;
	}

	static function stampOf(path:String):String {
		var st = FileSystem.stat(path);
		return st.size + " " + st.mtime.getTime();
	}

	function haveLime():Bool {
		var r = try Exec.run("haxelib", ["path", "lime"], 60) catch (_:Dynamic) null;
		if (r != null && r.code == 0)
			return true;
		if (Sys.getEnv("HXMUTATE_REQUIRE_LIME") == "1")
			Assert.fail("Lime is required (HXMUTATE_REQUIRE_LIME=1) and haxelib has no usable lime");
		else {
			Sys.println("*** SKIPPED: keeping a Lime build was NOT tested here: haxelib has no usable lime (set HXMUTATE_REQUIRE_LIME=1 to make this an error)");
			Assert.pass("skipped");
		}
		return false;
	}
}
