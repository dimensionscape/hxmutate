class TestMain {
	static function main() {
		if (Config.limit(20) != 10 || Config.limit(3) != 3)
			Sys.exit(1);
		if (!Other.same(1, 1) || Other.same(1, 2))
			Sys.exit(1);
	}
}
