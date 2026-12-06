package workers;

/** Runs this area's tests alone: `haxe tests/workers.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
