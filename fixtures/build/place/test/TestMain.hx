class TestMain {
	static function main() {
		if (Note.line("a", 2) != "a 2" || Note.line("a", 0) != "a") Sys.exit(1);
	}
}
