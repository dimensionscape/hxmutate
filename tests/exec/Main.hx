package exec;

/** Runs this area's tests alone: `haxe tests/exec.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
