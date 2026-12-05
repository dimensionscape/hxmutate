package hxmutate.rt;

/**
	The names the runner and the runtime agree on. Constants only: this module is compiled into
	the user's tests, so it depends on nothing. The formats are in `docs/formats.md`.
**/
class Env {
	/** The mutant to switch on: its number in the report. Unset or empty: none. Set by the runner. **/
	public static inline var ACTIVE = "HXMUTATE_ACTIVE";

	/** The build resource the mutator embeds: the table that maps `ACTIVE`'s number to an index. **/
	public static inline var IDS_RESOURCE = "hxmutate_ids";
}
