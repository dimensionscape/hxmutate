package report;

import hxmutate.Version;
import hxmutate.runner.Report;
import utest.Assert;

class TestReport extends utest.Test {
	/** `split("\x1f")` in a mutant: JSON has no raw control characters in a string, and Haxe's `Json` leaves most as they are. **/
	function testAControlCharacterIsEscapedInTheJson() {
		var text = [for (i in 0...128) String.fromCharCode(i)].join("");
		var json = Report.json({files: {a: {source: text}}});
		for (i in 0...json.length)
			if (json.charCodeAt(i) < 32 && json.charAt(i) != "\n")
				Assert.fail("a raw character " + json.charCodeAt(i));
		Assert.isTrue(json.indexOf("\\u001F") > 0);
		Assert.equals(text, haxe.Json.parse(json).files.a.source);
	}

	function testSummaryAsTheIntentShowsIt() {
		var c = {total: 42, killed: 35, timeout: 2, survived: 5, compileErrors: 0};
		Assert.same([
			"hxmutate: 42 mutants, 35 killed, 2 timeout, 5 survived, 0 compile errors",
			"mutation score: 88.1%",
			"report: reports/mutation.html"
		], Report.summary(c, "reports/mutation.html"));
	}

	/** The example of time.md: the summary says how long the timeouts took, when there were any. **/
	function testSummaryGivesTheTimeoutsTime() {
		var c = {total: 182, killed: 81, timeout: 21, survived: 46, noCoverage: 34, compileErrors: 0};
		Assert.equals("hxmutate: 182 mutants, 81 killed, 21 timeout, 46 survived, 34 no coverage, 0 compile errors (timeouts took 9 min 20 s)", Report.summary(c, "r.html", true, 560)[0]);
		Assert.equals("hxmutate: 42 mutants, 35 killed, 0 timeout, 5 survived, 0 compile errors", Report.summary({total: 42, killed: 35, timeout: 0, survived: 5, compileErrors: 0}, "r.html", false, 0)[0]);
		Assert.equals("26 s", Report.duration(26.4));
		Assert.equals("2 min", Report.duration(120));
		Assert.equals("1 h 5 min", Report.duration(3900));
		Assert.equals("1 h", Report.duration(3600));
	}

	/** The example of coverage.md, "NoCoverage". **/
	function testSummaryWithCoverage() {
		var c = {total: 3219, killed: 1204, timeout: 3, survived: 453, compileErrors: 2, noCoverage: 1557};
		Assert.same([
			"hxmutate: 3219 mutants, 1204 killed, 3 timeout, 453 survived, 1557 no coverage, 2 compile errors",
			"mutation score: 37.5% (72.7% of covered)",
			"report: reports/mutation.html"
		], Report.summary(c, "reports/mutation.html", true));
		Assert.equals("37.5%", Report.formatScore(Report.score(c)));
		Assert.equals("72.7%", Report.formatScore(Report.scoreOfCovered(c)));
	}

	function testNoCoverageCountsAsNotDetected() {
		var r = {id: "a", file: "A.hx", mutatorName: "M", replacement: "x", location: {start: {line: 1, column: 1}, end: {line: 1, column: 2}}};
		var results = [for (s in ["Killed", "NoCoverage", "NoCoverage", "Survived", "CompileError"]) {id: r.id, file: r.file, mutatorName: r.mutatorName, replacement: r.replacement, location: r.location, status: s}];
		var c = Report.counts(results);
		Assert.equals(2, c.noCoverage);
		Assert.equals("25.0%", Report.formatScore(Report.score(c)));
		Assert.equals("50.0%", Report.formatScore(Report.scoreOfCovered(c)));
		Assert.equals("n/a", Report.formatScore(Report.scoreOfCovered({total: 2, killed: 0, timeout: 0, survived: 0, compileErrors: 0, noCoverage: 2})));
	}

	function testScoreLeavesOutCompileErrors() {
		Assert.equals("100.0%", Report.formatScore(Report.score({total: 3, killed: 1, timeout: 0, survived: 0, compileErrors: 2})));
		Assert.equals("0.0%", Report.formatScore(Report.score({total: 1, killed: 0, timeout: 0, survived: 1, compileErrors: 0})));
		Assert.equals("n/a", Report.formatScore(Report.score({total: 2, killed: 0, timeout: 0, survived: 0, compileErrors: 2})));
	}

	function testIgnoredMutantsAreLeftOutOfTheScoreLikeCompileErrors() {
		var c = Report.counts([for (s in ["Killed", "Survived", "Ignored", "Ignored", "CompileError"]) {id: s, file: "a.hx", mutatorName: "M", replacement: "", location: {start: {line: 1, column: 1}, end: {line: 1, column: 2}}, status: s}]);
		Assert.equals(2, c.ignored);
		Assert.equals("50.0%", Report.formatScore(Report.score(c)));
		Assert.stringContains("1 survived, 2 ignored, 1 compile error", Report.summary(c, "r.html")[0]);
	}

	function testFrameworkIsTheReleaseVersion() {
		var report = Report.build("C:/p", [], []);
		Assert.equals("hxmutate", report.framework.name);
		Assert.equals(Version.VERSION, report.framework.version);
	}

	function testHtmlKeepsTheScriptClosed() {
		var report = Report.build("C:/p", [], ["a.hx" => "x"]);
		report.files = {"a.hx": {language: "haxe", source: "trace('</script><!--');", mutants: []}};
		var page = Report.html(report);
		Assert.stringContains(Report.ELEMENTS_URL, page);
		Assert.stringContains("<mutation-test-report-app", page);
		Assert.equals(2, page.split("</script>").length - 1);
	}
}
