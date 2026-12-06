package coverage;

/** Runs this area's tests alone: `haxe tests/coverage.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
