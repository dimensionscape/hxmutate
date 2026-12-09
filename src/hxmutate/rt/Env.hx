package hxmutate.rt;

/**
	The names the runner and the runtime agree on. Constants only: this module is compiled into
	the user's tests, so it depends on nothing. The formats are in `docs/formats.md`.
**/
class Env {
	/** The mutant to switch on: its id in the report (12 hex digits). Unset or empty: none. Set by the runner. **/
	public static inline var ACTIVE = "HXMUTATE_ACTIVE";

	/** A file the runtime appends what the tests reach to (`Coverage`). Set by the runner for the baseline only; unset or empty: nothing is recorded. **/
	public static inline var COVERAGE = "HXMUTATE_COVERAGE";

	/** `ACTIVE`'s value for a run that is a mutant's in every way but has no mutant: the tests under load (`workers.md`). No id is this, so nothing is switched on, and the run doesn't stop at its first failing test. **/
	public static inline var NO_MUTANT = "none";

	/** The build resource the mutator embeds: the table that maps `ACTIVE`'s id to an index (`ID=INDEX,ID=INDEX`). **/
	public static inline var IDS_RESOURCE = "hxmutate_ids";

	/** A file of test patterns, one per line: the tests this run executes (see `TestPick`). Unset or empty: all. Set by the runner. **/
	public static inline var TESTS = "HXMUTATE_TESTS";

	/** A file the test framework's adapter appends to: one line per test that ran, and the classes' dependencies (see `UtestAdapter`). Set by the runner. **/
	public static inline var RESULTS = "HXMUTATE_RESULTS";

	/** The number of the worker a test run is on, from 1 (`workers.md`). The baseline is on 1. Set by the runner, for the tests to read. **/
	public static inline var WORKER = "HXMUTATE_WORKER";
}
