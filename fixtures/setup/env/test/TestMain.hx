class TestMain {
	/** Passes only with the variable of `env` set: in the baseline and in every run of a mutant. **/
	static function main() {
		if (Sys.getEnv("HXMUTATE_FIXTURE_ENV") != "yes") {
			Sys.println("HXMUTATE_FIXTURE_ENV is not set");
			Sys.exit(1);
		}
		if (!Two.isTwo(2) || Two.isTwo(3))
			Sys.exit(1);
	}
}
