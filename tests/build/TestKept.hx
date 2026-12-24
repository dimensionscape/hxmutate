package build;

import haxe.Json;
import hxmutate.runner.Cli.Options;
import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	The build kept between runs (`hxmutate.md`, "Targets"): the next run uses it again when nothing it was made
	from has changed. Each test copies `fixtures/build/kept` into a folder of its own under `bin/`, so it can edit it.
**/
class TestKept extends utest.Test {
	static inline var SCRATCH = "bin/kept-run";
	static inline var USING = "hxmutate: using the last build: nothing it was made from has changed";
	static inline var BUILDING = "hxmutate: building the tests";

	var out:Array<String>;
	var err:Array<String>;
	var project:String;

	/** The machine's own haxelib repository. **/
	static var machine:Null<String>;

	function setup() {
		if (machine == null) {
			var p = new sys.io.Process("haxelib", ["config"]);
			machine = p.stdout.readAll().toString().trim();
			p.close();
			// Some tests give their runs another repository. Neko 2.3 can't unset a variable on Linux, so putting back
			// one that wasn't set leaves it empty, and haxelib then finds no repository: it is set from the start.
			Sys.putEnv("HAXELIB_PATH", machine);
		}
		forget(SCRATCH);
		copy("fixtures/build/kept", SCRATCH);
		project = SCRATCH + "/project";
	}

	function teardown() {
		forget(SCRATCH);
	}

	function testASecondRunUsesTheBuild() {
		Assert.equals(0, go(), err.join("\n"));
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
		var first = statuses();
		var made = stampOf(project + "/bin/test.n");
		Assert.equals(0, go());
		Assert.contains(USING, out);
		Assert.notContains(BUILDING, out);
		Assert.equals(made, stampOf(project + "/bin/test.n"));
		Assert.same(first, statuses());
		// The line comes where the building line did: before the baseline.
		Assert.isTrue(out.indexOf(USING) < out.indexOf("hxmutate: running the tests without mutants"));
	}

	function testAnEditToASourceOrATestBuildsAgain() {
		Assert.equals(0, go());
		var calc = File.getContent(project + "/src/Calc.hx");
		File.saveContent(project + "/src/Calc.hx", calc.replace("return age", "return 0 + age"));
		Assert.equals(0, go());
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
		Assert.equals(0, go());
		Assert.contains(USING, out);
		var main = File.getContent(project + "/test/Main.hx");
		File.saveContent(project + "/test/Main.hx", main + "\n// edited\n");
		Assert.equals(0, go());
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
	}

	function testAnEditOutsideTheProjectFolderBuildsAgain() {
		Assert.equals(0, go());
		Assert.equals(0, go());
		Assert.contains(USING, out);
		var lib = SCRATCH + "/lib/Offset.hx";
		File.saveContent(lib, File.getContent(lib).replace("return 18", "return 19"));
		var status = go();
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
		// The build has the new value: the test, which asks for 18, fails with no mutant.
		Assert.equals(2, status);
	}

	function testAListThenARunUsesTheBuild() {
		Assert.equals(0, go({list: true}));
		Assert.notContains(BUILDING, out);
		Assert.equals(0, go());
		Assert.contains(USING, out);
		Assert.notContains(BUILDING, out);
	}

	function testARunWhoseBaselineFailsKeepsTheBuild() {
		File.saveContent(project + "/fail.txt", "");
		Assert.equals(2, go());
		Assert.contains(BUILDING, out);
		FileSystem.deleteFile(project + "/fail.txt");
		Assert.equals(0, go(), err.join("\n"));
		Assert.contains(USING, out);
		Assert.notContains(BUILDING, out);
	}

	function testFreshBuildsAgain() {
		Assert.equals(0, go());
		Assert.equals(0, go({fresh: true}));
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
		Assert.equals(0, go());
		Assert.contains(USING, out);
	}

	function testAChangedOutputBuildsAgain() {
		Assert.equals(0, go());
		var program = project + "/bin/test.n";
		var bytes = File.getBytes(program);
		var w = File.append(program);
		w.writeString("x");
		w.close();
		Assert.notEquals(bytes.length, File.getBytes(program).length);
		Assert.equals(0, go());
		Assert.contains(BUILDING, out);
		Assert.equals(bytes.length, File.getBytes(program).length);
	}

	function testSettingsThatChangeTheBuildBuildAgain() {
		Assert.equals(0, go());
		File.saveContent(project + "/hxmutate.json", '{"hxml": "test.hxml", "concurrency": 1, "mutator": {"excludedMutations": ["BooleanLiteral"]}}');
		Assert.equals(0, go(), err.join("\n"));
		Assert.contains(BUILDING, out);
		// What doesn't change the build does not: the timeout.
		File.saveContent(project + "/hxmutate.json", '{"hxml": "test.hxml", "concurrency": 1, "timeoutMS": 9000, "mutator": {"excludedMutations": ["BooleanLiteral"]}}');
		Assert.equals(0, go());
		Assert.contains(USING, out);
	}

	/** A macro is typed in the compiler's macro context, so the program's own types don't show it: an edit to the macro alone builds again. **/
	function testAnEditToAMacroAloneBuildsAgain() {
		FileSystem.createDirectory(project + "/macro");
		File.saveContent(project + "/macro/AddField.hx", macroSource(1));
		File.saveContent(project + "/src/Extra.hx", "@:build(AddField.build())
class Extra {}
");
		File.saveContent(project + "/test.hxml", File.getContent(project + "/test.hxml").replace("-cp src", "-cp src
-cp macro"));
		File.saveContent(project + "/test/Main.hx", File.getContent(project + "/test/Main.hx").replace("Assert.isTrue(Calc.isAdult(18));", "Assert.isTrue(Calc.isAdult(18));
		Assert.equals(1, Extra.extra);"));
		Assert.equals(0, go(), err.join("
"));
		Assert.contains(BUILDING, out);
		Assert.equals(0, go());
		Assert.contains(USING, out);
		File.saveContent(project + "/macro/AddField.hx", macroSource(2));
		// The build has the new value, which the test refuses: the point is that it was made again.
		Assert.equals(2, go());
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
	}

	/** `-lib` names a library, and which version that is now is part of the build: switching it builds again, though the old version's files are as they were. **/
	function testSwitchingALibrarysVersionBuildsAgain() {
		var repo = withLibrary();
		Assert.equals(0, go(), err.join("
"));
		Assert.contains(BUILDING, out);
		Assert.equals(0, go());
		Assert.contains(USING, out);
		File.saveContent(repo + "/mylib/.current", "2.0.0");
		Assert.equals(0, go(), err.join("
"));
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
		Assert.equals(0, go());
		Assert.contains(USING, out);
	}

	function testSettingALibraryToADevFolderBuildsAgain() {
		var repo = withLibrary();
		Assert.equals(0, go(), err.join("
"));
		Assert.equals(0, go());
		Assert.contains(USING, out);
		FileSystem.createDirectory(SCRATCH + "/devlib");
		File.saveContent(SCRATCH + "/devlib/Greeting.hx", greeting(3));
		File.saveContent(repo + "/mylib/.dev", FileSystem.fullPath(SCRATCH + "/devlib"));
		Assert.equals(0, go(), err.join("
"));
		Assert.contains(BUILDING, out);
		Assert.notContains(USING, out);
	}

	/** A library that haxelib can't name keeps the build from being used (and kept). **/
	function testALibraryHaxelibCantNameIsBuiltEveryTime() {
		var repo = withLibrary();
		Assert.equals(0, go(), err.join("
"));
		FileSystem.rename(repo + "/mylib/.current", repo + "/mylib/.current-away");
		// With no current version `haxelib path` fails, and so does the compiler: the run stops, and nothing stale is used.
		Assert.equals(2, go());
		Assert.notContains(USING, out);
	}

	// ---- helpers

	static function macroSource(n:Int):String {
		return "#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

class AddField {
	public static function build():Array<Field> {
		var fields = Context.getBuildFields();
		fields.push({name: \"extra\", access: [APublic, AStatic], pos: Context.currentPos(), kind: FVar(macro :Int, macro $v{" + n + "})});
		return fields;
	}
}
";
	}

	static function greeting(n:Int):String {
		return "class Greeting {
	public static function n():Int {
		return " + n + ";
	}
}
";
	}

	/** A haxelib repository of the test's own (`HAXELIB_PATH` in `env`) with `mylib` in versions 1.0.0 (current) and 2.0.0, which the tests use; returns its folder. **/
	function withLibrary():String {
		var repo = FileSystem.fullPath(SCRATCH) + "/repo";
		for (v in ["1.0.0", "2.0.0"]) {
			var dir = repo + "/mylib/" + v.replace(".", ",").replace(".", ",");
			FileSystem.createDirectory(dir);
			File.saveContent(dir + "/haxelib.json", '{"name": "mylib", "version": "' + v + '", "classPath": "src"}');
			FileSystem.createDirectory(dir + "/src");
			File.saveContent(dir + "/src/Greeting.hx", greeting(v == "1.0.0" ? 1 : 2));
		}
		File.saveContent(repo + "/mylib/.current", "1.0.0");
		// The tests need utest, which comes from the machine's own repository.
		copy(machine + "/utest", repo + "/utest");
		File.saveContent(project + "/hxmutate.json", Json.stringify({hxml: "test.hxml", concurrency: 1, env: {HAXELIB_PATH: repo}}));
		File.saveContent(project + "/test.hxml", File.getContent(project + "/test.hxml") + "-lib mylib
");
		File.saveContent(project + "/test/Main.hx", File.getContent(project + "/test/Main.hx").replace("Assert.isTrue(Calc.isAdult(18));", "Assert.isTrue(Calc.isAdult(18));
		Assert.isTrue(Greeting.n() > 0);"));
		return repo;
	}

	function go(?o:Options):Int {
		out = [];
		err = [];
		if (o == null)
			o = {};
		var cwd = Sys.getCwd();
		var status = Runner.run(project, cwd, s -> out.push(s), s -> err.push(s), o);
		Sys.setCwd(cwd);
		return status;
	}

	/** The mutants of the last report with their statuses. **/
	function statuses():Array<String> {
		var r:Dynamic = Json.parse(File.getContent(project + "/reports/mutation.json"));
		var list = [];
		for (f in Reflect.fields(r.files))
			for (m in (Reflect.field(r.files, f).mutants : Array<Dynamic>))
				list.push(m.id + " " + m.status);
		return list;
	}

	static function stampOf(path:String):String {
		var st = FileSystem.stat(path);
		return st.size + " " + st.mtime.getTime();
	}

	static function copy(from:String, to:String):Void {
		FileSystem.createDirectory(to);
		for (f in FileSystem.readDirectory(from)) {
			if (f == "bin" || f == ".hxmutate" || f == "reports")
				continue;
			if (FileSystem.isDirectory(from + "/" + f))
				copy(from + "/" + f, to + "/" + f);
			else
				File.copy(from + "/" + f, to + "/" + f);
		}
	}

	static function forget(path:String):Void {
		if (FileSystem.exists(path))
			hxmutate.Files.deleteAll(path);
	}
}
