package limenative;

import hxmutate.runner.Exec;
import hxmutate.runner.Lime;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	A Lime project built for this machine's own target (`windows`, `linux` or `mac`, targets.md, "hxcpp"):
	one `lime build` with every mutant, C++ errors that make a file's mutants CompileError, and a second run
	that compiles only what changed. Each build takes tens of seconds, so there is one fixture and few runs.
	This needs Lime and hxcpp installed (`haxelib path lime`). Where Lime isn't the test says so and does not
	run; set `HXMUTATE_REQUIRE_LIME=1` (CI does) and a missing Lime fails the check instead.
**/
class TestLimeNative extends FixtureTest {
	static inline var AGAIN = "fixtures/limenative/out/again";
	static inline var OTHER = "fixtures/limenative/out/other";

	static function limeMissing():Null<String> {
		var r = try Exec.run("haxelib", ["path", "lime"], 60) catch (e:Dynamic) return "haxelib can't be started: " + e;
		return r.code == 0 ? null : "haxelib has no usable lime: " + (r.stdout + r.stderr).trim().split("\n")[0];
	}

	/** True when the test can go on. **/
	function haveLime():Bool {
		var why = limeMissing();
		if (why == null)
			return true;
		if (Sys.getEnv("HXMUTATE_REQUIRE_LIME") == "1")
			Assert.fail("Lime is required (HXMUTATE_REQUIRE_LIME=1) and " + why);
		else {
			Sys.println("*** SKIPPED: a native Lime build was NOT tested here: " + why + " (set HXMUTATE_REQUIRE_LIME=1 to make this an error)");
			Assert.pass("skipped: " + why);
		}
		return false;
	}

	/** The fixture's folder with `lime.target` set to this machine's. **/
	static function copyFixture(to:String, target:String) {
		if (FileSystem.exists(to))
			remove(to);
		copyFolder("fixtures/limenative/cpperror", to);
		var json = File.getContent(to + "/hxmutate.json");
		File.saveContent(to + "/hxmutate.json", json.replace('"target": "windows"', '"target": "$target"'));
	}

	function statuses(fixture:String):Array<String> {
		var all = [];
		var files = report(fixture).files;
		for (file in Reflect.fields(files))
			for (m in (Reflect.field(files, file).mutants : Array<Dynamic>))
				all.push(file + " " + m.status);
		all.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return all;
	}

	/** The object files the C++ compiler wrote in the kept build of `AGAIN`, name => time. **/
	function objects():Map<String, Float> {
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
		look(AGAIN + "/.hxmutate/build/" + Lime.machine() + "/obj/obj");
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

	function testBuiltOnceRunPerMutantAndASecondRunCompilesOnlyWhatChanged() {
		if (!haveLime())
			return;
		copyFixture(AGAIN, Lime.machine());
		Assert.equals(0, run("limenative/out/again"), err.join("\n"));
		// The tests ran as the program Lime built: Calc's mutants are Killed. The C++ of the Cell comparison
		// is rejected by the C++ compiler, so the mutants of Buffer.hx are CompileError with its message.
		Assert.same(["src/Buffer.hx CompileError", "src/Buffer.hx CompileError", "src/Buffer.hx CompileError", "src/Calc.hx Killed", "src/Calc.hx Killed"], statuses("limenative/out/again"));
		var buffer:Array<Dynamic> = Reflect.field(report("limenative/out/again").files, "src/Buffer.hx").mutants;
		for (m in buffer) {
			Assert.stringContains("hxm_not_written", m.statusReason);
			Assert.stringContains("(at src/Buffer.hx:3)", m.statusReason);
		}
		Assert.equals("hxmutate: 5 mutants, 2 killed, 0 timeout, 0 survived, 0 no coverage, 3 compile errors", out[out.length - 3]);
		// Only the kept build is left of the run's working folder, with its object files.
		var left = FileSystem.readDirectory(AGAIN + "/.hxmutate");
		left.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		Assert.same(["build", "kept"], left);
		var first = objects();
		Assert.isTrue(first.keys().hasNext());

		// Nothing changed: the build is used again, and nothing is compiled.
		Assert.equals(0, run("limenative/out/again"), err.join("\n"));
		Assert.contains("hxmutate: using the last build: nothing it was made from has changed", out);
		Assert.same([], compiled(first, objects()));
		Assert.equals("hxmutate: 5 mutants, 2 killed, 0 timeout, 0 survived, 0 no coverage, 3 compile errors", out[out.length - 3]);

		// Built again with nothing changed: the C++ that was written is the same and the compiler is not asked for more than
		// the file whose C++ had an error in the first pass (Buffer), Lime's own application file and the tables.
		Assert.equals(0, hxmutate.runner.Runner.run("fixtures/limenative/out/again", Sys.getCwd(), s -> out.push(s), s -> err.push(s), {list: true, fresh: true}), err.join("\n"));
		var second = objects();
		var again = compiled(first, second);
		Assert.isTrue(again.length <= 6, again.join(", "));
		Assert.isFalse(has(again, "Calc"), again.join(", "));
		Assert.isFalse(has(again, "CalcTest"), again.join(", "));
		Assert.isFalse(has(again, "TestMain"), again.join(", "));

		// One function changed: its class is compiled again, and no other class of the project.
		var calc = File.getContent(AGAIN + "/src/Calc.hx");
		File.saveContent(AGAIN + "/src/Calc.hx", calc.replace("age >= 18", "age > 17"));
		Assert.equals(0, run("limenative/out/again"), err.join("\n"));
		var third = compiled(second, objects());
		Assert.isTrue(has(third, "Calc"), third.join(", "));
		Assert.isFalse(has(third, "CalcTest"), third.join(", "));
		Assert.isFalse(has(third, "TestMain"), third.join(", "));
		Assert.isTrue(third.length <= 6, third.join(", "));
	}

	function testATargetOfAnotherMachineStopsTheRunAndNamesIt() {
		var other = Lime.machine() == "mac" ? "windows" : "mac";
		if (FileSystem.exists(OTHER))
			remove(OTHER);
		FileSystem.createDirectory(OTHER);
		File.saveContent(OTHER + "/hxmutate.json", '{"lime": {"target": "$other"}}');
		Assert.equals(2, run("limenative/out/other"));
		Assert.equals(1, err.length);
		Assert.stringContains('"lime.target" is "$other"', err[0]);
		Assert.stringContains('this machine is', err[0]);
		Assert.isTrue(Left.nothing(OTHER + "/.hxmutate"));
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
