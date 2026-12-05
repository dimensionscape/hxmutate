class TestMain {
	static function main() {
		if (!Dist.shorter(1, 2) || !Dist.same(1, 1))
			Sys.exit(1);
	}
}
