/** The prepare step: writes the hxml that hxmutate builds, in a folder that is ignored. **/
class Make {
	static function main() {
		if (!sys.FileSystem.exists("out"))
			sys.FileSystem.createDirectory("out");
		sys.io.File.saveContent("out/test.hxml", "-cp src\n-cp test\n-main TestMain\n--interp\n");
	}
}
