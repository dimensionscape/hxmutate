class TestMain {
	static function main() {
		if (Name.len("abc") != 3 || Name.len(null) != 0) Sys.exit(1);
		if (!Name.blank("") || Name.blank("x")) Sys.exit(1);
	}
}
