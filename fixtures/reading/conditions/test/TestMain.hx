class TestMain {
	static function main() {
		// every function runs, but nothing checks its answer
		Wrap.plain(0);
		Wrap.gated(0);
		Wrap.inner(0);
	}
}
