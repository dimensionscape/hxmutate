package build;

import hxmutate.runner.CompilerErrors;
import utest.Assert;

class TestCompilerErrors extends utest.Test {
	function testFindsErrorsInMutants() {
		var out = "src/Other.hx:3: characters 1-5 : Unknown identifier : x\r\n"
			+ "hxmutate-mutant[src/Dist.hx|60|65|EqualityOperator|0]:1: character 1 : Cannot compare Meters and Meters\n"
			+ "hxmutate-mutant[src/Dist.hx|60|65|EqualityOperator|0]:1: character 1 : Void should be Bool\n";
		var found = CompilerErrors.inMutants(out);
		Assert.same(["src/Dist.hx|60|65|EqualityOperator|0"], [for (k in found.keys()) k]);
		Assert.equals("Cannot compare Meters and Meters", found.get("src/Dist.hx|60|65|EqualityOperator|0"));
	}

	function testClassicError() {
		var errors = CompilerErrors.parse("src/Name.hx:5: characters 11-19 : Null safety: Cannot access \"length\" of a nullable value.\n");
		Assert.equals(1, errors.length);
		Assert.isNull(errors[0].key);
		Assert.same({file: "src/Name.hx", line: 5}, errors[0].at);
		Assert.equals("Null safety: Cannot access \"length\" of a nullable value.", errors[0].message);
	}

	function testLinesRange() {
		var errors = CompilerErrors.parse("src/Loop.hx:4: lines 4-8 : Missing return: Int\n");
		Assert.same({file: "src/Loop.hx", line: 4}, errors[0].at);
	}

	function testTheCallTraceBelongsToTheError() {
		var out = "C:\\HaxeToolkit\\haxe\\std/haxe/macro/ExprTools.hx:288: characters 12-17 : Uncaught exception Unsupported expression: x\n"
			+ "C:\\HaxeToolkit\\haxe\\std/haxe/macro/ExprTools.hx:252: characters 26-41 : Called from here\n"
			+ "src/Opt.hx:5: characters 12-44 : Called from here\n"
			+ "src/Use.hx:3: characters 10-24 : Called from here\n";
		var errors = CompilerErrors.parse(out);
		Assert.equals(1, errors.length);
		Assert.same({file: "C:\\HaxeToolkit\\haxe\\std/haxe/macro/ExprTools.hx", line: 288}, errors[0].at);
		Assert.same(["src/Opt.hx:5", "src/Use.hx:3"], [for (p in errors[0].trace) p.file + ":" + p.line].filter(s -> s.indexOf("std") < 0));
	}

	function testIndentedTraceLines() {
		var out = "src/A.hx:2: characters 1-5 : Boom\n  src/B.hx:7: characters 1-5 : Called from here\n";
		var errors = CompilerErrors.parse(out);
		Assert.equals(1, errors.length);
		Assert.same([{file: "src/B.hx", line: 7}], errors[0].trace);
	}

	function testPrettyErrors() {
		var out = "\x1b[30;41m ERROR \x1b[0m hxmutate-mutant[src/Dist.hx|81|86|EqualityOperator|0]\n"
			+ "   | Cannot compare Meters and Meters\n\n"
			+ "[ERROR] src/Name.hx:5: characters 11-19\n\n"
			+ " 5 |    return s.length;\n"
			+ "   |           ^^^^^^^^\n"
			+ "   | Null safety: Cannot access \"length\" of a nullable value.\n\n"
			+ "      252 |      var x = getValue(y);\n"
			+ "          |                ^^^^^^^^^^^^^^^\n"
			+ "          | Called from here\n\n"
			+ "      ->  src/Use.hx:3: characters 10-24\n\n"
			+ "        3 |   return Opt.flag(true);\n"
			+ "          |          ^^^^^^^^^^^^^^\n"
			+ "          | Called from here\n";
		var errors = CompilerErrors.parse(out);
		Assert.equals(2, errors.length);
		Assert.equals("src/Dist.hx|81|86|EqualityOperator|0", errors[0].key);
		Assert.equals("Cannot compare Meters and Meters", errors[0].message);
		Assert.isNull(errors[1].key);
		Assert.same({file: "src/Name.hx", line: 5}, errors[1].at);
		Assert.equals("Null safety: Cannot access \"length\" of a nullable value.", errors[1].message);
		Assert.same([{file: "src/Use.hx", line: 3}], errors[1].trace);
		var found = CompilerErrors.inMutants(out);
		Assert.equals("Cannot compare Meters and Meters", found.get("src/Dist.hx|81|86|EqualityOperator|0"));
	}

	function testWarningsAreNotErrors() {
		Assert.equals(0, CompilerErrors.parse("src/A.hx:2: characters 1-5 : Warning : Unused thing\n").length);
		Assert.equals(0, CompilerErrors.parse("[WARNING] src/A.hx:2: characters 1-5\n\n   | Unused thing\n").length);
	}

	/** A build macro that fails says `Build failure` at the class afterwards: not an error of its own. **/
	function testBuildFailureBelongsToTheErrorBefore() {
		var out = "src/G.hx:3: characters 2-30 : this function can't hold a mutant\nsrc/G.hx:1: characters 2-21 : Build failure\n";
		var errors = CompilerErrors.parse(out);
		Assert.equals(1, errors.length);
		Assert.same([{file: "src/G.hx", line: 1}], errors[0].trace);
	}
}