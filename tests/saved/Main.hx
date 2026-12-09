package saved;

/** Runs this area's tests alone: `haxe tests/saved.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
