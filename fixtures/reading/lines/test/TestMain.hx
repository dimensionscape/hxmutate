class TestMain {
	static function main() {
		if (Size.of("small") != 11 || Size.of("large") != 15 || Size.label("small") != "size S" || Size.countDown(5) != 3)
			Sys.exit(1);
	}
}
