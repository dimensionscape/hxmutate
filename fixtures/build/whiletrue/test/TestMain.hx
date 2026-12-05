class TestMain {
	static function main() {
		if (Loop.firstPositive([-1, 0, 3]) != 3) Sys.exit(1);
		if (!Loop.isZero(0) || Loop.isZero(1)) Sys.exit(1);
	}
}
