/** The prepare step of build one: writes the hxml hxmutate builds, and says which step wrote it. **/
class MakeOne {
	static function main() {
		if (!sys.FileSystem.exists("out"))
			sys.FileSystem.createDirectory("out");
		sys.io.File.saveContent("out/test.hxml", "-cp ../src\n-cp test\n-lib utest\n-main Main\n--interp\n");
		sys.io.File.saveContent("out/by.txt", "MakeOne");
	}
}
