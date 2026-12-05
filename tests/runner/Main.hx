package runner;

/** Runs this area's tests alone: `haxe tests/runner.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
