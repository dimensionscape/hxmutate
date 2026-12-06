package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.runner.Build.Built;
import hxmutate.runner.Report.MutantResult;

/**
	`--only ID` (`reading.md`, "Testing one mutant again"): the mutants named, and the exit status
	for them. Runner builds and runs the baseline, then runs only what `select` gave.
**/
class Only {
	/** The built mutants that `ids` name, in the build's order. An id that names no mutant is a Failure (exit status 2). **/
	public static function select(built:Built, ids:Array<String>):Built {
		for (id in ids)
			if (!Lambda.exists(built.mutants, m -> m.id == id))
				throw new Failure('no mutant has the id $id: after an edit a mutant\'s id may have changed; list them again with --list');
		var wanted = new Map<String, Bool>();
		for (id in ids)
			wanted.set(id, true);
		return {
			mutants: [for (m in built.mutants) if (wanted.exists(m.id)) m],
			reasons: built.reasons
		};
	}

	/** 0 when every mutant named has status `Killed` or `Timeout`, else 1. **/
	public static function status(results:Array<MutantResult>):Int {
		for (r in results)
			if (r.status != "Killed" && r.status != "Timeout")
				return 1;
		return 0;
	}
}
