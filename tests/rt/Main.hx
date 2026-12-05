package rt;

/** Runs this area's tests alone: `haxe tests/rt.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
