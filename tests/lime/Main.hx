package lime;

/** Runs this area's tests alone: `haxe tests/lime.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
