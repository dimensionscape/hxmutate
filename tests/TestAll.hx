/**
	The whole suite: every area's cases. A lane never edits this file; it adds its test classes to
	its own area's `Cases.hx`. Each area also has a `Main` and a `tests/AREA.hxml` that run it alone.
**/
class TestAll {
	static function main() {
		utest.UTest.run([].concat(util.Cases.all())
			.concat(config.Cases.all())
			.concat(report.Cases.all())
			.concat(exec.Cases.all())
			.concat(rt.Cases.all())
			.concat(build.Cases.all())
			.concat(baseline.Cases.all())
			.concat(places.Cases.all())
			.concat(mutators.Cases.all())
			.concat(runner.Cases.all())
			.concat(coverage.Cases.all())
			.concat(reading.Cases.all())
			.concat(selection.Cases.all())
			.concat(lime.Cases.all())
			.concat(workers.Cases.all())
			.concat(saved.Cases.all())
			.concat(jsnode.Cases.all())
			.concat(configfile.Cases.all()));
	}
}
