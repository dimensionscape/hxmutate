package report;

/** Runs this area's tests alone: `haxe tests/report.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
