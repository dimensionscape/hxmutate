package hxcpp;

/** Runs this area's tests alone: `haxe tests/hxcpp.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
