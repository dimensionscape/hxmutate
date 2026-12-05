class TestMain {
	static function main() {
		if (!Guarded.same(1, 1) || Guarded.same(1, 2)) Sys.exit(1);
		if (!Guarded.sameAgain(1, 1) || Guarded.sameAgain(1, 2)) Sys.exit(1);
		if (!Free.differ(1, 2) || Free.differ(1, 1)) Sys.exit(1);
	}
}
