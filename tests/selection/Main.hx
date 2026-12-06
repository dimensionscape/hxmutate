package selection;

/** Runs this area's tests alone: `haxe tests/selection.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
