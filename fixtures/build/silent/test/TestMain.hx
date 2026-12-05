class TestMain {
	static function main() {
		if (!Same.same(1, 1) || Same.same(1, 2)) Sys.exit(1);
	}
}
