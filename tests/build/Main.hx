package build;

/** Runs this area's tests alone: `haxe tests/build.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
