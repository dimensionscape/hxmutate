class TestMain {
	static function main() {
		if (!Chain.isSmall(0) || !Chain.isSmall(19) || Chain.isSmall(20))
			Sys.exit(1);
	}
}
