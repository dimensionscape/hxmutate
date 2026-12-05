class TestMain {
	static function main() {
		if (!Gate.both(true, true) || Gate.both(true, false))
			Sys.exit(1);
	}
}
