package util;

/** Runs this area's tests alone: `haxe tests/util.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
