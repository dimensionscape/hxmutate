package places;

import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/** Where mutants go: the walk over the code, how they are numbered and listed, and the report that follows. **/
class TestPlaces extends FixtureTest {
	function testBasic() {
		Assert.equals(0, run("places/basic"));
		Assert.same([
			"hxmutate: 14 mutants, 10 killed, 1 timeout, 3 survived, 0 compile errors",
			"mutation score: 78.6%",
			"report: reports/mutation.html"
		], out.slice(out.length - 3));

		var r = report("places/basic");
		Assert.equals("2", r.schemaVersion);
		Assert.same(["src/Calc.hx"], Reflect.fields(r.files));
		var file:Dynamic = Reflect.field(r.files, "src/Calc.hx");
		Assert.equals("haxe", file.language);
		Assert.equals(File.getContent("fixtures/places/basic/src/Calc.hx"), file.source);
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
		Assert.isTrue(FileSystem.exists("fixtures/places/basic/reports/mutation.html"));
		Assert.isFalse(FileSystem.exists("fixtures/places/basic/reports/.hxmutate"));
	}

	function testUnknownMutatorInNoMutate() {
		Assert.equals(2, run("places/bad-meta"));
		Assert.stringContains('@:noMutate: "Nope" is not a mutator', err.join("\n"));
	}

	function testEmptyDefaultCase() {
		// An empty `default:` has a null expression; mutating past it used to crash.
		Assert.equals(0, run("places/empty-default"));
		Assert.equals(0, err.length);
		Assert.equals("mutation score: 100.0%", out[out.length - 2]);
	}
}
