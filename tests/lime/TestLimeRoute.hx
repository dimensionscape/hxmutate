package lime;

import haxe.crypto.Md5;
import hxmutate.runner.Exec;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/**
	A project built from a Lime project file (`fixtures/lime/basic`), through `lime` in `hxmutate.json`.
	This needs Lime installed (`haxelib path lime`). Where it isn't the test says so and does not run;
	set `HXMUTATE_REQUIRE_LIME=1` (CI does) and a missing Lime fails the check instead.
**/
class TestLimeRoute extends FixtureTest {
	static inline var FIXTURE = "lime/basic";

	/** The reason Lime can't be used, or null when it can. **/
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
			Sys.println("*** SKIPPED: the Lime route was NOT tested here: " + why + " (set HXMUTATE_REQUIRE_LIME=1 to make this an error)");
			Assert.pass("skipped: " + why);
		}
		return false;
	}

	/** The user's own build of the fixture, as `lime build neko` leaves it: the program's path, or null. **/
	function ownBuild(dir:String):Null<String> {
		var r = Exec.run("haxelib", ["run", "lime", "build", "neko", "-release"], 300, dir);
		return r.code == 0 ? dir + "/bin/neko/bin/CalcTests.exe" : null;
	}

	function fingerprint(file:String):String {
		var s = FileSystem.stat(file);
		return Md5.make(File.getBytes(file)).toHex() + " " + s.size + " " + s.mtime.getTime();
	}

	function testMutatesAProjectBuiltFromProjectXml() {
		if (!haveLime())
			return;
		var dir = "fixtures/" + FIXTURE;
		// The user's own build comes first; hxmutate must leave it alone.
		var own = ownBuild(dir);
		Assert.notNull(own, "lime build neko of the fixture failed");
		if (own == null)
			return;
		var before = fingerprint(own);

		Assert.equals(0, run(FIXTURE));
		Assert.equals("hxmutate: 17 mutants, 8 killed, 0 timeout, 2 survived, 5 no coverage, 2 compile errors", out[out.length - 3]);

		var files = report(FIXTURE).files;
		var calc:Array<Dynamic> = Reflect.field(files, "src/Calc.hx").mutants;
		var dist:Array<Dynamic> = Reflect.field(files, "src/Dist.hx").mutants;
		var statuses = [for (m in calc) m.status].concat([for (m in dist) m.status]);
		statuses.sort(Reflect.compare);
		Assert.same(["CompileError", "CompileError", "Killed", "Killed", "Killed", "Killed", "Killed", "Killed", "Killed", "Killed", "NoCoverage", "NoCoverage", "NoCoverage", "NoCoverage", "NoCoverage", "Survived", "Survived"], statuses);
		Assert.equals("Cannot compare Meters and Meters", [for (m in dist) if (m.status == "CompileError") m.statusReason][0]);

		// Per-test selection works in this build too: the survivors name the test class that reaches them.
		var survivors = readText(dir + "/reports/survivors.txt");
		Assert.isTrue(survivors.indexOf("tests: CalcTest") >= 0);

		// The project's own build is untouched, and the run left nothing of its own behind.
		Assert.equals(before, fingerprint(own));
		Assert.isFalse(FileSystem.exists(dir + "/.hxmutate"));
	}
}
