package hxcpp;

import hxmutate.runner.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	Whole runs on hxcpp (targets.md, "hxcpp", "C++ that doesn't compile", "Building again"). Each
	fixture is built to C++ once or twice, which takes a while: there are few of them.
**/
class TestCppRuns extends FixtureTest {
	static inline var AGAIN = "fixtures/hxcpp/out/again";

	function statuses(fixture:String):Array<String> {
		var all = [];
		var files = report(fixture).files;
		for (file in Reflect.fields(files))
			for (m in (Reflect.field(files, file).mutants : Array<Dynamic>))
				all.push(file + " " + m.status);
		all.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return all;
	}

	function testBuiltOnceAndRunPerMutantWithTheStatusesOfNeko() {
		var log = FileSystem.fullPath("fixtures/hxcpp/out") + "/words.log";
		if (FileSystem.exists(log))
			FileSystem.deleteFile(log);
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", log);
		var status = run("hxcpp/basic");
		Sys.putEnv("HXMUTATE_FIXTURE_LOG", "");
		Assert.equals(0, status, err.join("\n"));
		Assert.same([
			"src/Calc.hx Killed", "src/Calc.hx Killed", "src/Calc.hx Survived", "src/Spare.hx NoCoverage", "src/Spare.hx NoCoverage", "src/Words.hx Killed"
		], statuses("hxcpp/basic"));
		Assert.equals("hxmutate: 6 mutants, 3 killed, 0 timeout, 1 survived, 2 no coverage, 0 compile errors", out[out.length - 3]);
		Assert.isTrue(FileSystem.exists("fixtures/hxcpp/basic/out/cpp/TestMain" + (Sys.systemName() == "Windows" ? ".exe" : "")));
		Assert.isFalse(FileSystem.exists("fixtures/hxcpp/basic/.hxmutate"));
		// Per-test selection: WordsTest runs in the baseline and for the one mutant in Words.hx, not for Calc's.
		Assert.equals(2, File.getContent(log).trim().split("\n").length);
	}

	function testAMutantThatHaxeAcceptsAndTheCppCompilerRejectsIsACompileError() {
		Assert.equals(0, run("hxcpp/cpperror"), err.join("\n"));
		Assert.same(["src/Buffer.hx CompileError", "src/Buffer.hx CompileError", "src/Buffer.hx CompileError", "src/Calc.hx Killed", "src/Calc.hx Killed"], statuses("hxcpp/cpperror"));
		var files = report("hxcpp/cpperror").files;
		for (m in (Reflect.field(files, "src/Buffer.hx").mutants : Array<Dynamic>)) {
			Assert.stringContains("hxm_not_written", m.statusReason);
			// the message of the C++ compiler, and where in the Haxe file
			Assert.stringContains("error", m.statusReason);
			Assert.stringContains("(at src/Buffer.hx:3)", m.statusReason);
		}
		Assert.equals("hxmutate: 5 mutants, 2 killed, 0 timeout, 0 survived, 0 no coverage, 3 compile errors", out[out.length - 3]);
	}

	function testCppThatStillFailsWithNoMutantIsTheProjectsError() {
		Assert.equals(2, run("hxcpp/broken"));
		Assert.equals(1, err.length);
		Assert.stringContains("the test build doesn't compile", err[0]);
		Assert.stringContains("hxm_not_written", err[0]);
		Assert.isFalse(FileSystem.exists("fixtures/hxcpp/broken/reports"));
		Assert.isFalse(FileSystem.exists("fixtures/hxcpp/broken/.hxmutate"));
	}

	/** The object files the C++ compiler wrote in `fixture`'s build, name => time. **/
	function objects(fixture:String):Map<String, Float> {
		var found = new Map<String, Float>();
		function look(dir:String) {
			for (f in FileSystem.readDirectory(dir)) {
				var path = dir + "/" + f;
				if (FileSystem.isDirectory(path)) {
					if (f != "__pch")
						look(path);
				} else if (f.endsWith(".obj") || f.endsWith(".o"))
					found.set(f, FileSystem.stat(path).mtime.getTime());
			}
		}
		look('fixtures/$fixture/out/cpp/obj');
		return found;
	}

	/** The names of the object files that are new or newer in `after`. **/
	function compiled(before:Map<String, Float>, after:Map<String, Float>):Array<String> {
		var names = [for (n => t in after) if (!before.exists(n) || before.get(n) != t) n];
		names.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return names;
	}

	/** True when a class (`Calc`) has an object file in `names`; the file's name is the compiler's own: a hash, `_`, the class. **/
	function has(names:Array<String>, cls:String):Bool {
		return names.filter(n -> n.endsWith("_" + cls + ".obj") || n.endsWith("_" + cls + ".o")).length > 0;
	}

	function testASecondRunCompilesOnlyTheCppThatChanged() {
		copyFixture("fixtures/hxcpp/basic", AGAIN);
		Assert.equals(0, run("hxcpp/out/again"), err.join("\n"));
		var first = objects("hxcpp/out/again");
		Assert.isTrue(first.keys().hasNext());

		// Nothing changed: nothing is compiled.
		Assert.equals(0, run("hxcpp/out/again"), err.join("\n"));
		var second = objects("hxcpp/out/again");
		Assert.same([], compiled(first, second));

		// One function more in Spare.hx, whose mutants come first in the build: its class, the one that
		// includes its header and the table of mutants are compiled again, and not Words or Calc.
		var spare = File.getContent(AGAIN + "/src/Spare.hx");
		File.saveContent(AGAIN + "/src/Spare.hx", spare.substr(0, spare.lastIndexOf("}")) + "\n\tpublic static function small(n:Int):Bool {\n\t\treturn n < 3;\n\t}\n}\n");
		Assert.equals(0, run("hxcpp/out/again"), err.join("\n"));
		var third = compiled(second, objects("hxcpp/out/again"));
		Assert.isTrue(has(third, "Spare"), third.join(", "));
		Assert.isFalse(has(third, "Words"), third.join(", "));
		Assert.isFalse(has(third, "Calc"), third.join(", "));
		Assert.isFalse(has(third, "CalcTest"), third.join(", "));
		Assert.isTrue(third.length <= 4, third.join(", "));

		// A change in one function: its class is compiled again, and no other class of the project.
		var calc = File.getContent(AGAIN + "/src/Calc.hx");
		File.saveContent(AGAIN + "/src/Calc.hx", calc.replace("age >= 18", "age > 17"));
		var before = objects("hxcpp/out/again");
		Assert.equals(0, run("hxcpp/out/again"), err.join("\n"));
		var fourth = compiled(before, objects("hxcpp/out/again"));
		Assert.isTrue(has(fourth, "Calc"), fourth.join(", "));
		Assert.isFalse(has(fourth, "Words"), fourth.join(", "));
		Assert.isFalse(has(fourth, "Spare"), fourth.join(", "));
		Assert.isFalse(has(fourth, "TestMain"), fourth.join(", "));
	}

	static function copyFixture(from:String, to:String) {
		if (FileSystem.exists(to))
			remove(to);
		copyFolder(from, to);
	}

	static function copyFolder(from:String, to:String) {
		FileSystem.createDirectory(to);
		for (f in FileSystem.readDirectory(from)) {
			if (f == "reports" || f == "out" || f == ".hxmutate")
				continue;
			if (FileSystem.isDirectory('$from/$f'))
				copyFolder('$from/$f', '$to/$f');
			else
				File.copy('$from/$f', '$to/$f');
		}
	}

	static function remove(path:String) {
		for (f in FileSystem.readDirectory(path)) {
			if (FileSystem.isDirectory('$path/$f'))
				remove('$path/$f');
			else
				FileSystem.deleteFile('$path/$f');
		}
		FileSystem.deleteDirectory(path);
	}
}
