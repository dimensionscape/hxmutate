import haxe.Json;
import hxmutate.Runner;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** Runs hxmutate over the fixture projects in fixtures/. Each runs the Haxe compiler. **/
class TestRunner extends utest.Test {
	var out:Array<String>;
	var err:Array<String>;

	function run(fixture:String):Int {
		out = [];
		err = [];
		return Runner.run("fixtures/" + fixture, Sys.getCwd(), s -> out.push(s), s -> err.push(s));
	}

	function report(fixture:String, dir = "reports"):Dynamic {
		return Json.parse(File.getContent('fixtures/$fixture/$dir/mutation.json'));
	}

	function testBasic() {
		Assert.equals(0, run("basic"));
		Assert.same([
			"hxmutate: 14 mutants, 10 killed, 1 timeout, 3 survived, 0 compile errors",
			"mutation score: 78.6%",
			"report: reports/mutation.html"
		], out.slice(out.length - 3));

		var r = report("basic");
		Assert.equals("2", r.schemaVersion);
		Assert.same(["src/Calc.hx"], Reflect.fields(r.files));
		var file:Dynamic = Reflect.field(r.files, "src/Calc.hx");
		Assert.equals("haxe", file.language);
		Assert.equals(File.getContent("fixtures/basic/src/Calc.hx"), file.source);
		var mutants:Array<Dynamic> = file.mutants;
		Assert.same([for (i in 1...15) Std.string(i)], [for (m in mutants) m.id]);
		Assert.same([
			"EqualityOperator:age > 18:Killed",
			"EqualityOperator:age < 18:Killed",
			"LogicalOperator:a || b:Survived",
			"EqualityOperator:x >= 0:Survived",
			"EqualityOperator:x <= 0:Killed",
			"ConditionalExpression:true:Killed",
			"ConditionalExpression:false:Killed",
			"EqualityOperator:x >= 0:Timeout",
			"EqualityOperator:x <= 0:Killed",
			"ConditionalExpression:false:Killed",
			"LogicalOperator:a || b:Killed",
			"BooleanLiteral:(s.length == 0):Killed",
			"EqualityOperator:s.length != 0:Killed",
			"BooleanLiteral:false:Survived"
		], [for (m in mutants) '${m.mutatorName}:${m.replacement}:${m.status}']);
		// `\t\treturn age >= 18;` on line 5: columns start at 1 and the end is exclusive.
		Assert.same({start: {line: 5, column: 10}, end: {line: 5, column: 19}}, mutants[0].location);
		Assert.isTrue(FileSystem.exists("fixtures/basic/reports/mutation.html"));
		Assert.isFalse(FileSystem.exists("fixtures/basic/reports/.hxmutate"));
	}

	function testCompileErrorsDontStopTheRun() {
		Assert.equals(0, run("compile-errors"));
		Assert.equals("hxmutate: 3 mutants, 1 killed, 0 timeout, 0 survived, 2 compile errors", out[out.length - 3]);
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
		var mutants:Array<Dynamic> = Reflect.field(report("compile-errors").files, "src/Dist.hx").mutants;
		Assert.same(["CompileError", "CompileError", "Killed"], [for (m in mutants) m.status]);
		Assert.equals("Cannot compare Meters and Meters", mutants[0].statusReason);
	}

	function testThresholdBreak() {
		Assert.equals(1, run("threshold"));
		Assert.equals("report: out/report/mutation.html", out[out.length - 1]);
		Assert.isTrue(FileSystem.exists("fixtures/threshold/out/report/mutation.json"));
		Assert.same(["hxmutate: mutation score 0.0% is below thresholds.break, 50"], err);
	}

	function testFailingBaseline() {
		Assert.equals(2, run("failing"));
		Assert.equals(1, err.length);
		Assert.isTrue(err[0].startsWith("hxmutate: error: the tests fail with no mutant active; they must pass before mutation testing."));
	}

	function testUtestProjectNeedsOnlyTheHxml() {
		Assert.equals(0, run("utest"));
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
	}

	function testUnknownMutatorInNoMutate() {
		Assert.equals(2, run("bad-meta"));
		Assert.stringContains('@:noMutate: "Nope" is not a mutator', err.join("\n"));
	}

	function testEmptyDefaultCase() {
		// An empty `default:` has a null expression; mutating past it used to crash.
		Assert.equals(0, run("empty-default"));
		Assert.equals(0, err.length);
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
	}

	function testMissingConfig() {
		Assert.equals(2, run("no-such-project"));
		Assert.isTrue(err[0].startsWith("hxmutate: error: no folder at"));
		Assert.equals(2, Runner.run("tests", Sys.getCwd(), s -> {}, s -> err.push(s)));
		Assert.isTrue(err[1].startsWith("hxmutate: error: hxmutate.json: not found in"));
	}
}
