class TestMain {
	static function main() {
		if (Use.level() != 1) Sys.exit(1);
		if (!Other.same(1, 1) || Other.same(1, 2)) Sys.exit(1);
	}
}
