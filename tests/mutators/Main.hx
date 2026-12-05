package mutators;

/** Runs this area's tests alone: `haxe tests/mutators.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
