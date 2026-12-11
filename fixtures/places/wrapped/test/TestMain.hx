class TestMain {
	static function main() {
		if (Service.limit(20) != 10 || Service.limit(3) != 3)
			Sys.exit(1);
		Service.note(1);
	}
}
