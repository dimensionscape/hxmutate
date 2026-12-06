package reading;

/** Runs this area's tests alone: `haxe tests/reading.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
