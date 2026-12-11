class TestMain {
	static function main() {
		if (Name.len("abcd", 2) != 2 || Name.len("ab", 5) != 2 || Name.len(null, 1) != 0) Sys.exit(1);
		if (!Name.blank("") || Name.blank("x")) Sys.exit(1);
	}
}
