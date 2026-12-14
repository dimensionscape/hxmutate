package configfile;

/** Runs this area's tests alone: `haxe tests/configfile.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
