package limenative;

/** Runs this area's tests alone: `haxe tests/limenative.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
