package browser;

/** Runs this area's tests alone: `haxe tests/browser.hxml`. **/
class Main {
	static function main() {
		utest.UTest.run(Cases.all());
	}
}
