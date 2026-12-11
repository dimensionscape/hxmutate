/** Must not run: build one has a prepare of its own. **/
class Make {
	static function main() {
		throw "the shared prepare ran in build one";
	}
}
