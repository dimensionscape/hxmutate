package baseline;

/** Runs this area's tests alone: `haxe tests/baseline.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
