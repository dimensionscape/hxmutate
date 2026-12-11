package places;

import haxe.crypto.Sha1;
import hxmutate.Manifest;
import hxmutate.MutatorSettings;
import hxmutate.runner.Exec;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** Where mutants go: the walk over the code, how they are numbered and listed, and the report that follows. **/
class TestPlaces extends FixtureTest {
	/**
		precision.md, "Only code the source holds": a build macro wraps every body in code at the body's position.
		The source text at that position is the body, so the `==` the macro wrote has no mutant; the body's own do.
	**/
	function testCodeAMacroWroteAtTheUsersPositionHasNoMutant() {
		var m = checkBuild("places/wrapped");
		Assert.equals(0, m.code, m.stderr);
		var list = Manifest.read("fixtures/places/wrapped/out/mutants.json");
		Assert.same([
			"Service.limit:EqualityOperator:n >= 10",
			"Service.limit:EqualityOperator:n <= 10",
			"Service.limit:ConditionalExpression:true",
			"Service.limit:ConditionalExpression:false",
			"Service.note:EqualityOperator:n >= 0",
			"Service.note:EqualityOperator:n <= 0",
			"Service.note:ConditionalExpression:true",
			"Service.note:ConditionalExpression:false",
			"Service.note:AssignmentOperator:Probe.entered -= 0"
		], [for (e in list) '${e.fn.name}:${e.mutatorName}:${e.replacement}']);
	}

	function testBasic() {
		Assert.equals(0, run("places/basic"));
		Assert.same([
			"mutation score: 78.6% (78.6% of covered)",
			"report: reports/mutation.html"
		], out.slice(out.length - 2));
		// The summary says how long the timeout took (`time.md`).
		var summary = out[out.length - 3];
		Assert.isTrue(summary.startsWith("hxmutate: 14 mutants, 10 killed, 1 timeout, 3 survived, 0 no coverage, 0 compile errors (timeouts took "), summary);
		Assert.isTrue(summary.endsWith(")"), summary);

		var r = report("places/basic");
		Assert.equals("2", r.schemaVersion);
		Assert.same(["src/Calc.hx"], Reflect.fields(r.files));
		var file:Dynamic = Reflect.field(r.files, "src/Calc.hx");
		Assert.equals("haxe", file.language);
		Assert.equals(File.getContent("fixtures/places/basic/src/Calc.hx"), file.source);
		var mutants:Array<Dynamic> = file.mutants;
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

	function testIdsComeFromTheSource() {
		Assert.equals(0, run("places/basic"));
		var mutants:Array<Dynamic> = Reflect.field(report("places/basic").files, "src/Calc.hx").mutants;
		var ids = [for (m in mutants) (m.id : String)];
		var seen = new Map<String, Bool>();
		for (id in ids) {
			Assert.isTrue(~/^[0-9a-f]{12}$/.match(id), 'id $id is 12 hex digits');
			Assert.isFalse(seen.exists(id), 'id $id appears twice');
			seen.set(id, true);
		}
		// The two ids in hxmutate.md, "Ids" and "Command line".
		Assert.equals("b35f972822f6", ids[0]);
		Assert.equals("26dc4aea9409", ids[1]);
		Assert.equals(sha1("src/Calc.hx\nCalc.isAdult\nEqualityOperator\nage >= 18\nage > 18\n0"), ids[0]);
		// The id of the condition `x > 0` in `sign` replaced by `false`.
		Assert.equals(sha1("src/Calc.hx\nCalc.sign\nConditionalExpression\nx > 0\nfalse\n0"), ids[6]);
	}

	function testIdsDoNotMoveWhenAnotherFunctionChanges() {
		var dir = "fixtures/places/basic";
		var original = File.getContent('$dir/src/Calc.hx');
		var before = checkIds("places/basic");
		try {
			File.saveContent('$dir/src/Calc.hx', original.split("return age >= 18;").join("\n\n\n\t\treturn age >= 21;"));
			var after = checkIds("places/basic");
			File.saveContent('$dir/src/Calc.hx', original);
			Assert.notEquals(before[0], after[0]);
			Assert.same(before.slice(2), after.slice(2));
		} catch (e:Dynamic) {
			File.saveContent('$dir/src/Calc.hx', original);
			throw e;
		}
	}

	function testUnknownMutatorInNoMutate() {
		Assert.equals(2, run("places/bad-meta"));
		Assert.stringContains('@:noMutate: "Nope" is not a mutator', err.join("\n"));
	}

	function testEmptyDefaultCase() {
		// An empty `default:` has a null expression; mutating past it used to crash.
		Assert.equals(0, run("places/empty-default"));
		Assert.equals(0, err.length);
		Assert.equals("mutation score: 100.0% (100.0% of covered)", out[out.length - 2]);
	}

	// Thread 9eecd10d09bb: code a macro copies or writes is mutated once per copy.
	function testACopyAMacroMakesIsTheSamePlace() {
		var m = checkBuild("places/copies");
		Assert.isFalse(m.timedOut);
		Assert.equals(0, m.code);
		var list = Manifest.read("fixtures/places/copies/out/mutants.json");
		// `Box<T>` is copied for `Box<Int>` and `Box<String>`: each `n > 10` is one place, with its own mutants.
		// `Item.same` has one. The code that `macro { ... }` blocks write has none, in any file.
		Assert.same([
			"src/Box.hx:Box.isBig:EqualityOperator:n >= 10",
			"src/Box.hx:Box.isBig:EqualityOperator:n <= 10",
			"src/Box.hx:Box.limit:EqualityOperator:n >= 10",
			"src/Box.hx:Box.limit:EqualityOperator:n <= 10",
			"src/Box.hx:Box.limit:ConditionalExpression:true",
			"src/Box.hx:Box.limit:ConditionalExpression:false",
			"src/Item.hx:Item.same:EqualityOperator:name != other.name"
		], [for (e in list) '${e.file}:${e.fn.name}:${e.mutatorName}:${e.replacement}']);
		var seen = new Map<String, Bool>();
		for (e in list) {
			Assert.isFalse(seen.exists(e.id), 'id ${e.id} appears twice');
			seen.set(e.id, true);
		}
		// The function's lines are the lines of the file it is written in.
		Assert.same({name: "Box.isBig", first: 12, last: 14}, list[0].fn);
	}

	function testASwitchedMutantChangesEveryCopy() {
		var m = checkBuild("places/copies");
		Assert.equals(0, m.code);
		var big = [for (e in Manifest.read("fixtures/places/copies/out/mutants.json")) if (e.fn.name == "Box.isBig" && e.replacement == "n >= 10") e.id];
		Assert.equals(1, big.length);
		Assert.equals("big false false", runCopies(""));
		Assert.equals("big true true", runCopies(big[0]));
		Assert.equals("big false false", runCopies("ffffffffffff"));
	}

	/** What the `copies` test prints in its build with `HXMUTATE_ACTIVE` set to `id`: the line that starts with `big`. **/
	function runCopies(id:String):String {
		var dir = FileSystem.fullPath("fixtures/places/copies").split("\\").join("/");
		var cwd = Sys.getCwd();
		Sys.setCwd(dir);
		Sys.putEnv("HXMUTATE_ACTIVE", id);
		var result = Exec.run("haxe", [
			"-cp", FileSystem.fullPath(cwd + "src").split("\\").join("/"),
			"-D", 'hxmutate_settings=$dir/out/settings.json',
			"--macro", "hxmutate.Mutator.apply()",
			"test.hxml"
		], 60);
		Sys.putEnv("HXMUTATE_ACTIVE", "");
		Sys.setCwd(cwd);
		Assert.equals(0, result.code, result.stderr);
		return [for (l in result.stdout.split("\n")) if (l.indexOf("big") == 0) l.split("\r").join("")][0];
	}


	function testFilesOutsideTheBuild() {
		// The two macro modules and `Names`, which only a macro uses, match `mutate` and aren't in the test build.
		Assert.equals(0, run("places/copies"));
		Assert.contains("hxmutate: 3 files match mutate but are not in the test build", out);
		Assert.equals(0, run("places/basic"));
		Assert.isFalse(Lambda.exists(out, s -> s.indexOf("not in the test build") >= 0));
	}

	// Thread ebc7eb7ba34e: build time doubles with each term of an `||` chain.
	function testAChainOfTwentyTermsCostsNothing() {
		var m = checkBuild("places/chain");
		Assert.isFalse(m.timedOut, "the check build of a 20-term chain didn't finish in a minute");
		Assert.equals(0, m.code);
		Assert.isTrue(m.seconds < 8, 'took ${m.seconds} s');
		// 20 `==` and 19 `||`.
		Assert.equals(39, Manifest.read("fixtures/places/chain/out/mutants.json").length);
	}

	function testAChainStillMeansWhatItMeans() {
		Assert.equals(0, run("places/chain"));
		Assert.same(["hxmutate: 39 mutants, 39 killed, 0 timeout, 0 survived, 0 no coverage, 0 compile errors"], out.filter(s -> s.indexOf(" mutants, ") > 0));
	}

	/** The check build over a fixture, as the runner does it, in `fixtures/NAME/out`, with a minute to finish. **/
	function checkBuild(name:String) {
		var dir = FileSystem.fullPath('fixtures/$name').split("\\").join("/");
		var out = '$dir/out';
		if (!FileSystem.exists(out))
			FileSystem.createDirectory(out);
		MutatorSettings.write('$out/settings.json', {root: dir, mutate: ["src/**/*.hx"], manifest: '$out/mutants.json', exclude: []});
		if (FileSystem.exists('$out/mutants.json'))
			FileSystem.deleteFile('$out/mutants.json');
		var cwd = Sys.getCwd();
		Sys.setCwd(dir);
		var result = Exec.run("haxe", [
			"-cp", FileSystem.fullPath(cwd + "src").split("\\").join("/"),
			"-D", 'hxmutate_settings=$out/settings.json',
			"--macro", "hxmutate.Mutator.apply()",
			"--no-output", "test.hxml"
		], 60);
		Sys.setCwd(cwd);
		return result;
	}

	/** The ids a check build over the fixture gives, in order. **/
	function checkIds(name:String):Array<String> {
		Assert.equals(0, checkBuild(name).code);
		return [for (e in Manifest.read('fixtures/$name/out/mutants.json')) e.id];
	}

	static function sha1(text:String):String {
		return Sha1.encode(text).substr(0, 12);
	}
}
