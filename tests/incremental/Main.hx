package incremental;

/** Runs this area's tests alone: `haxe tests/incremental.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
