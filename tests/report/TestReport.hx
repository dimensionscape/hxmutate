package report;

import hxmutate.Version;
import hxmutate.runner.Report;
import utest.Assert;

class TestReport extends utest.Test {
	function testSummaryAsTheIntentShowsIt() {
		var c = {total: 42, killed: 35, timeout: 2, survived: 5, compileErrors: 0};
		Assert.same([
			"hxmutate: 42 mutants, 35 killed, 2 timeout, 5 survived, 0 compile errors",
			"mutation score: 88.1%",
			"report: reports/mutation.html"
		], Report.summary(c, "reports/mutation.html"));
	}

	function testScoreLeavesOutCompileErrors() {
		Assert.equals("100.0%", Report.formatScore(Report.score({total: 3, killed: 1, timeout: 0, survived: 0, compileErrors: 2})));
		Assert.equals("0.0%", Report.formatScore(Report.score({total: 1, killed: 0, timeout: 0, survived: 1, compileErrors: 0})));
		Assert.equals("n/a", Report.formatScore(Report.score({total: 2, killed: 0, timeout: 0, survived: 0, compileErrors: 2})));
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
