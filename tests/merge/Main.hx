package merge;

/** Runs this area's tests alone: `haxe tests/merge.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
