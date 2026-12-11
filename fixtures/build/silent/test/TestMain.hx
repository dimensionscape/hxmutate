class TestMain {
	static function main() {
		if (!Same.same(1, 1) || Same.same(1, 2)) Sys.exit(1);
		if (!Diff.differ(1, 2) || Diff.differ(1, 1)) Sys.exit(1);
	}
}
