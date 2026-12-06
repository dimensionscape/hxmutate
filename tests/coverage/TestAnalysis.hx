package coverage;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

using StringTools;

/** `coverageAnalysis`: what `"all"` gives, and that it gives what `"off"` gives for every mutant that was reached. **/
class TestAnalysis extends FixtureTest {
	static inline var SCRATCH = "fixtures/coverage/copies";

	/** The example of `coverage.md`, "Reached": `a > 0 && b > 0` with `a` equal to 0. **/
	function testWhatTheTestsDontReachIsNoCoverage() {
		Assert.equals(0, run("coverage/reached"));
		var by = statuses("coverage/reached/reports");
		for (m in ["3 EqualityOperator a >= 0", "3 EqualityOperator a <= 0", "3 LogicalOperator a > 0 || b > 0", "3 ConditionalExpression true", "3 ConditionalExpression false"])
			Assert.notEquals("NoCoverage", by.get(m), m);
		for (m in ["3 EqualityOperator b >= 0", "3 EqualityOperator b <= 0", "4 BooleanLiteral false", "9 EqualityOperator a != 0"])
			Assert.equals("NoCoverage", by.get(m), m);
		Assert.equals("hxmutate: 10 mutants, 5 killed, 0 timeout, 1 survived, 4 no coverage, 0 compile errors", out[out.length - 3]);
		Assert.equals("mutation score: 50.0% (83.3% of covered)", out[out.length - 2]);
		Assert.isTrue(out.filter(s -> s.startsWith("NoCoverage ")).length == 4);
		Assert.isTrue(out.filter(s -> s.startsWith("hxmutate: ") && s.indexOf(" mutants to run,") > 0)[0].startsWith("hxmutate: 6 mutants to run, "));
	}

	/** `perTest` is `all` until the test-framework adapter exists, and it is the default. **/
	function testPerTestIsTheDefault() {
		copy("coverage/reached", "default", null);
		Assert.equals(0, run("coverage/copies/default"));
		Assert.equals("mutation score: 50.0% (83.3% of covered)", out[out.length - 2]);
	}

	function testOffHasNoCoverageNumbers() {
		copy("coverage/reached", "off", "off");
		Assert.equals(0, run("coverage/copies/off"));
		Assert.isTrue(out[out.length - 3].endsWith("0 compile errors") && out[out.length - 3].indexOf("no coverage") < 0);
		Assert.equals("mutation score: 50.0%", out[out.length - 2]);
	}

	/** The break threshold is compared with the first score, the one that counts no coverage as not detected. **/
	function testBreakIsComparedWithTheFirstScore() {
		copy("coverage/reached", "break", "all", ', "thresholds": {"break": 60}');
		Assert.equals(1, run("coverage/copies/break"));
		Assert.same(["hxmutate: mutation score 50.0% is below thresholds.break, 60"], err);
	}

	/** Every mutant that was reached gets the status it gets with no coverage analysis; one that wasn't reached can only survive. **/
	function testAllAndOffAgree() {
		for (fixture in ["coverage/reached", "mutators/LogicalOperator", "mutators/ConditionalExpression"]) {
			var name = fixture.replace("/", "-");
			copy(fixture, name + "-all", "all");
			copy(fixture, name + "-off", "off");
			Assert.equals(run("coverage/copies/" + name + "-all"), run("coverage/copies/" + name + "-off"), fixture);
			var all = statuses("coverage/copies/" + name + "-all/reports");
			var off = statuses("coverage/copies/" + name + "-off/reports");
			var keys = [for (k in all.keys()) k];
			Assert.isTrue(keys.length > 0, fixture);
			Assert.equals(keys.length, [for (k in off.keys()) k].length, fixture);
			for (k in keys)
				Assert.equals(all.get(k) == "NoCoverage" ? "Survived" : all.get(k), off.get(k), '$fixture: $k');
		}
	}

	/** `LINE MUTATOR REPLACEMENT` => status. **/
	function statuses(dir:String):Map<String, String> {
		var r = Json.parse(File.getContent('fixtures/$dir/mutation.json'));
		var by = new Map<String, String>();
		for (f in Reflect.fields(r.files))
			for (m in (Reflect.field(r.files, f).mutants : Array<Dynamic>))
				by.set('${m.location.start.line} ${m.mutatorName} ${m.replacement}', m.status);
		return by;
	}

	/** A copy of fixture `from` in `copies/to` with `coverageAnalysis` set (null: left out) and `more` added to its configuration. **/
	function copy(from:String, to:String, analysis:Null<String>, more = "") {
		var target = '$SCRATCH/$to';
		if (FileSystem.exists(target))
			remove(target);
		copyFolder('fixtures/$from', target);
		var config = Json.parse(File.getContent('$target/hxmutate.json'));
		Reflect.deleteField(config, "coverageAnalysis");
		var text = Json.stringify(config);
		if (analysis != null)
			text = text.substr(0, text.length - 1) + ', "coverageAnalysis": "$analysis"}';
		File.saveContent('$target/hxmutate.json', text.substr(0, text.length - 1) + more + "}");
	}

	static function copyFolder(from:String, to:String) {
		FileSystem.createDirectory(to);
		for (f in FileSystem.readDirectory(from)) {
			if (f == "reports" || f == "out" || f == ".hxmutate" || f == "expected.txt")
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

	function setupClass() {
		if (!FileSystem.exists(SCRATCH))
			FileSystem.createDirectory(SCRATCH);
	}

	function teardownClass() {
		if (FileSystem.exists(SCRATCH))
			remove(SCRATCH);
	}
}
