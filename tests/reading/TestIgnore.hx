package reading;

import hxmutate.Failure;
import hxmutate.runner.Config;
import sys.io.File;
import utest.Assert;

/** `ignore` in `hxmutate.json` (`reading.md`, "Mutants no test can kill"). **/
class TestIgnore extends FixtureTest {
	function fails(text:String):String {
		try {
			Config.parse(text);
		} catch (f:Failure) {
			return f.message;
		}
		return null;
	}

	function testDefaultIsEmpty() {
		Assert.equals(0, Config.parse('{"hxml": "t.hxml"}').ignore.length);
	}

	function testEntriesAreReadAsTheyAre() {
		var list = Config.parse('{"hxml": "t.hxml", "ignore": [{"id": "abc", "reason": "why"}]}').ignore;
		Assert.equals(1, list.length);
		Assert.equals("abc", list[0].id);
		Assert.equals("why", list[0].reason);
	}

	function testErrorsNameTheFileAndField() {
		var shape = 'hxmutate.json: field "ignore" must be a list of {"id", "reason"} objects';
		Assert.equals(shape, fails('{"hxml": "t.hxml", "ignore": {}}'));
		Assert.equals(shape, fails('{"hxml": "t.hxml", "ignore": ["abc"]}'));
		Assert.equals(shape, fails('{"hxml": "t.hxml", "ignore": [{"id": "abc"}]}'));
		Assert.equals('hxmutate.json: unknown field "ignore.note"', fails('{"hxml": "t.hxml", "ignore": [{"id": "abc", "reason": "r", "note": 1}]}'));
		Assert.equals('hxmutate.json: field "ignore" needs an "id": the id of a mutant', fails('{"hxml": "t.hxml", "ignore": [{"id": "", "reason": "r"}]}'));
		Assert.equals('hxmutate.json: field "ignore" needs an "id": the id of a mutant', fails('{"hxml": "t.hxml", "ignore": [{"id": 1, "reason": "r"}]}'));
		Assert.equals('hxmutate.json: field "ignore" needs a "reason" that isn\'t empty (mutant abc)', fails('{"hxml": "t.hxml", "ignore": [{"id": "abc", "reason": "  "}]}'));
	}

	/** An ignored mutant is `Ignored` with its reason, is not run, is left out of `survivors.txt`, and an entry that names no mutant is counted. **/
	function testRunLeavesOutTheListedMutants() {
		out = [];
		err = [];
		Assert.equals(0, run("reading/ignore"));
		Assert.equals(File.getContent("fixtures/reading/ignore/expected.txt"), File.getContent("fixtures/reading/ignore/reports/survivors.txt"));
		Assert.isTrue(out.indexOf("Ignored EqualityOperator src/Calc.hx:3 x >= 0") >= 0);
		Assert.isTrue(out.indexOf("hxmutate: 1 entry in ignore names no mutant") >= 0);
		var summary = [for (l in out) if (l.indexOf("compile error") >= 0) l];
		Assert.equals(1, summary.length);
		Assert.stringContains(", 1 ignored, 0 compile errors", summary[0]);
		var found = false;
		var files:Dynamic = report("reading/ignore").files;
		for (f in Reflect.fields(files))
			for (m in (Reflect.field(files, f).mutants : Array<Dynamic>))
				if (m.id == "47b717c18a5d") {
					found = true;
					Assert.equals("Ignored", m.status);
					Assert.equals("equivalent for these tests: x >= 0 differs only at 0", m.statusReason);
				}
		Assert.isTrue(found);
	}
}
