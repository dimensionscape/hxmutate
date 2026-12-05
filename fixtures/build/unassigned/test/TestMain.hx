class TestMain {
	static function main() {
		var l = new Lines(["ab", "c"]);
		if (l.total() != 3) Sys.exit(1);
		if (new Lines([]).isEmpty() != true) Sys.exit(1);
		if (new Lines(["x"]).isEmpty()) Sys.exit(1);
	}
}
