package build;

import utest.Assert;

/** Building with every mutant, and what is left out when the compiler refuses some. **/
class TestBuild extends FixtureTest {
	/** The report's mutants of `file`, as `LINE STATUS` (with ` REASON` when it has one). **/
	function mutantsOf(fixture:String, file:String):Array<String> {
		var mutants:Array<Dynamic> = Reflect.field(report(fixture).files, file).mutants;
		return [for (m in mutants) m.location.start.line + " " + m.status + (m.statusReason == null ? "" : " " + m.statusReason)];
	}

	function statusesOf(fixture:String, file:String):Array<String> {
		return [for (s in mutantsOf(fixture, file)) s.split(" ")[1]];
	}

	function testCompileErrorsDontStopTheRun() {
		Assert.equals(0, run("build/compile-errors"));
		Assert.equals("hxmutate: 3 mutants, 1 killed, 0 timeout, 0 survived, 2 compile errors", out[out.length - 3]);
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
		var mutants:Array<Dynamic> = Reflect.field(report("build/compile-errors").files, "src/Dist.hx").mutants;
		Assert.same(["CompileError", "CompileError", "Killed"], [for (m in mutants) m.status]);
		Assert.equals("Cannot compare Meters and Meters", mutants[0].statusReason);
	}

	/** Thread b74d46a823fb: the hxml asks for `-D message.reporting=pretty`; the result is the same. **/
	function testPrettyErrorsAreTheSame() {
		Assert.equals(0, run("build/pretty"));
		Assert.equals("hxmutate: 3 mutants, 1 killed, 0 timeout, 0 survived, 2 compile errors", out[out.length - 3]);
		var mutants:Array<Dynamic> = Reflect.field(report("build/pretty").files, "src/Dist.hx").mutants;
		Assert.same(["CompileError", "CompileError", "Killed"], [for (m in mutants) m.status]);
		Assert.equals("Cannot compare Meters and Meters", mutants[0].statusReason);
	}

	/** Thread 9e9acac357bd: the compiler says where the variable is used, not where the mutant is. **/
	function testErrorAwayFromTheMutantLeavesOutItsFunction() {
		Assert.equals(0, run("build/unassigned"));
		var all = mutantsOf("build/unassigned", "src/Lines.hx");
		var inTotal = [for (s in all) if (Std.parseInt(s) >= 14 && Std.parseInt(s) <= 19) s];
		Assert.isTrue(inTotal.length > 0);
		for (s in inTotal) {
			Assert.stringContains("CompileError", s);
			Assert.stringContains("Local variable record used without being initialized (at src/Lines.hx:17)", s);
		}
		var others = [for (s in all) if (inTotal.indexOf(s) < 0) s.split(" ")[1]];
		Assert.isTrue(others.length > 0);
		for (s in others)
			Assert.isTrue(s == "Killed" || s == "Survived");
	}

	/** Thread 1b4d5e12ba1d: a `while (true)` that can now fall off the end of its function. **/
	function testMissingReturnLeavesOutItsFunction() {
		Assert.equals(0, run("build/whiletrue"));
		var all = mutantsOf("build/whiletrue", "src/Loop.hx");
		var inLoop = [for (s in all) if (Std.parseInt(s) <= 9) s];
		Assert.isTrue(inLoop.length > 0);
		for (s in inLoop)
			Assert.stringContains("CompileError Missing return: Int (at src/Loop.hx:", s);
		var others = [for (s in all) if (Std.parseInt(s) > 9) s.split(" ")[1]];
		Assert.same(["Killed"], others);
	}

	/** Thread ecfa5e707497: every mutant of the condition breaks null safety's narrowing. **/
	function testNullSafetyLeavesOutItsFunction() {
		Assert.equals(0, run("build/nullsafe"));
		var all = mutantsOf("build/nullsafe", "src/Name.hx");
		var inLen = [for (s in all) if (Std.parseInt(s) <= 7) s];
		Assert.isTrue(inLen.length >= 3);
		for (s in inLen)
			Assert.stringContains("CompileError Null safety: Cannot access \"length\" of a nullable value. (at src/Name.hx:5)", s);
		Assert.same(["Killed"], [for (s in all) if (Std.parseInt(s) > 7) s.split(" ")[1]]);
	}

	/** Thread 09d985508bd4: the macro fails inside the standard library; the call trace names the file. **/
	function testMacroArgumentLeavesOutTheFileThatCalledIt() {
		Assert.equals(0, run("build/macroarg"));
		var use = mutantsOf("build/macroarg", "src/Use.hx");
		Assert.isTrue(use.length > 0);
		for (s in use) {
			Assert.stringContains("CompileError", s);
			Assert.stringContains("(at ", s);
		}
		Assert.same(["Killed"], statusesOf("build/macroarg", "src/Other.hx").filter(s -> s == "Killed").slice(0, 1));
	}

	/** An error that belongs to the project, not to a mutant: still exit 2, and it says so. **/
	function testTheProjectsOwnErrorStopsTheRun() {
		Assert.equals(2, run("build/broken"));
		var message = err.join("\n");
		Assert.stringContains("the test build doesn't compile", message);
		Assert.stringContains("Unknown identifier : missing", message);
	}

	/** An error that no function or file explains, with a mutant in the build: it stops the run and says so. **/
	function testAMutantThatTheCompilerDoesntNameStopsTheRun() {
		Assert.equals(2, run("build/silent"));
		var message = err.join("\n");
		Assert.stringContains("a mutant breaks the test build and the compiler doesn't say which", message);
		Assert.stringContains("something after typing broke", message);
	}
}