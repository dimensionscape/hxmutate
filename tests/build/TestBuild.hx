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

	/**
		hxmutate.md, Type safety: `name + " " - n` fails at `name + " "`, on the mutant's own line but not
		at the mutant. Only that place's mutant is left out; the function's other mutants run.
	**/
	function testAnErrorOnAMutantsLineLeavesOutThatPlaceOnly() {
		Assert.equals(0, run("build/place"));
		var all = mutantsOf("build/place", "src/Note.hx");
		var onLine3 = [for (m in all) if (StringTools.startsWith(m, "3 ")) m];
		Assert.equals(1, onLine3.length, all.join(" | "));
		Assert.equals("CompileError", onLine3[0].split(" ")[1]);
		for (m in all)
			if (!StringTools.startsWith(m, "3 "))
				Assert.notEquals("CompileError", m.split(" ")[1], m);
	}

	/**
		Thread 45c6a2edc260: the hxml has `-cp ../../src`, so the compiler names the file `../../src/Calc.hx`,
		relative to `dir`. A BlockStatement mutant of a `try` used as a value fails at the original block; that
		name must still find the project's file, and the run go on with that place left out.
	**/
	function testARelativeClassPathStillFindsTheFile() {
		Assert.equals(0, run("build/relative-cp"), err.join("\n"));
		var all = mutantsOf("build/relative-cp", "src/Calc.hx");
		Assert.isTrue(Lambda.exists(all, m -> m.split(" ")[1] == "CompileError"), all.join(" | "));
		Assert.isTrue(Lambda.exists(all, m -> m.split(" ")[1] == "Killed"), all.join(" | "));
	}

	function testCompileErrorsDontStopTheRun() {
		Assert.equals(0, run("build/compile-errors"));
		Assert.equals("hxmutate: 3 mutants, 1 killed, 0 timeout, 0 survived, 0 no coverage, 2 compile errors", out[out.length - 3]);
		Assert.equals("mutation score: 100.0% (100.0% of covered)", out[out.length - 2]);
		var mutants:Array<Dynamic> = Reflect.field(report("build/compile-errors").files, "src/Dist.hx").mutants;
		Assert.same(["CompileError", "CompileError", "Killed"], [for (m in mutants) m.status]);
		Assert.equals("Cannot compare Meters and Meters", mutants[0].statusReason);
	}

	/** Thread b74d46a823fb: the hxml asks for `-D message.reporting=pretty`; the result is the same. **/
	function testPrettyErrorsAreTheSame() {
		Assert.equals(0, run("build/pretty"));
		Assert.equals("hxmutate: 3 mutants, 1 killed, 0 timeout, 0 survived, 0 no coverage, 2 compile errors", out[out.length - 3]);
		var mutants:Array<Dynamic> = Reflect.field(report("build/pretty").files, "src/Dist.hx").mutants;
		Assert.same(["CompileError", "CompileError", "Killed"], [for (m in mutants) m.status]);
		Assert.equals("Cannot compare Meters and Meters", mutants[0].statusReason);
	}

	/**
		Threads 9e9acac357bd and 1b4d5e12ba1d: the compiler reports the error away from the mutant. The
		mutators' rules (lane D) now stop those mutants from being made, so what is left to check is that the
		run ends in a report and the other function's mutants run; `strict` makes such an error whatever the rules.
	**/
	function testAssigningConditionEndsInAReport() {
		Assert.equals(0, run("build/unassigned"));
		var all = mutantsOf("build/unassigned", "src/Lines.hx");
		Assert.isTrue(all.length > 0);
		Assert.equals("Killed", all[all.length - 1].split(" ")[1]);
	}

	function testWhileTrueEndsInAReport() {
		Assert.equals(0, run("build/whiletrue"));
		var all = mutantsOf("build/whiletrue", "src/Loop.hx");
		Assert.equals("12 Killed", all[all.length - 1]);
	}

	function testErrorAtAFunctionLeavesOutItsMutantsOnly() {
		Assert.equals(0, run("build/strict"));
		var guarded = mutantsOf("build/strict", "src/Guarded.hx");
		Assert.equals(2, guarded.length);
		Assert.stringContains("CompileError this function can't hold a mutant (at src/Guarded.hx:3)", guarded[0]);
		Assert.stringContains("CompileError this function can't hold a mutant (at src/Guarded.hx:7)", guarded[1]);
		Assert.same(["Killed"], statusesOf("build/strict", "src/Free.hx"));
	}
	/**
		Thread ecfa5e707497, and precision.md, "Narrowing a compile error": the three mutants of `s != null` break null
		safety's narrowing and are `CompileError`; the four of `s.length > max` were left out with their function and run.
	**/
	function testNullSafetyLeavesOutOnlyTheMutantsThatBreakIt() {
		Assert.equals(0, run("build/nullsafe"), err.join("\n"));
		var all = mutantsOf("build/nullsafe", "src/Name.hx");
		var onCondition = [for (s in all) if (Std.parseInt(s) == 4) s];
		Assert.equals(3, onCondition.length, all.join(" | "));
		for (s in onCondition)
			Assert.stringContains("CompileError Null safety: Cannot access \"length\" of a nullable value. (at src/Name.hx:5)", s);
		var onLength = [for (s in all) if (Std.parseInt(s) == 5) s];
		Assert.equals(4, onLength.length, all.join(" | "));
		for (s in onLength)
			Assert.notEquals("CompileError", s.split(" ")[1], s);
		Assert.same(["Killed"], [for (s in all) if (Std.parseInt(s) > 8) s.split(" ")[1]]);
	}

	/**
		precision.md, "Finding the file": a macro fails after typing, at a position of its own, whenever Config has a
		guard in it. No error names a file with mutants, the build with no mutant compiles, and the mutants of Config
		are found by building half the files at a time. They are `CompileError`; the other file's mutants run.
	**/
	function testTheFileWhoseMutantsBreakTheBuildIsFound() {
		Assert.equals(0, run("build/findfile"), err.join("\n"));
		var config = mutantsOf("build/findfile", "src/Config.hx");
		Assert.equals(4, config.length, config.join(" | "));
		for (s in config)
			Assert.stringContains("CompileError Config can't be read with a guard in it", s);
		Assert.same(["Killed"], statusesOf("build/findfile", "src/Other.hx"));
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

	/** An error that no function or file explains, and no one file's mutants cause (it takes those of two): it stops the run and says so. **/
	function testAMutantThatTheCompilerDoesntNameStopsTheRun() {
		Assert.equals(2, run("build/silent"));
		var message = err.join("\n");
		Assert.stringContains("a mutant breaks the test build and the compiler doesn't say which", message);
		Assert.stringContains("something after typing broke", message);
	}
}