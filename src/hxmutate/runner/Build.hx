package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.Manifest;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.MutatorSettings;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.PlanData;

using StringTools;

/** What the build gave: every mutant, and why the ones that were left out were. **/
typedef Built = {
	mutants:Array<ManifestEntry>,
	/** Mutant key => the compiler's message, for the mutants left out. **/
	reasons:Map<String, String>
}

/**
	Builds the tests with every mutant in them and leaves out the mutants that don't type-check:
	write the settings, run the compiler, read its errors, and try again until it types. Item C1
	replaces the one rule here (an error at a mutant's own position) with the ladder of the design.
**/
class Build {
	public static function run(plan:PlanData, cfg:Settings):Built {
		var exclude:Array<String> = [];
		var reasons = new Map<String, String>();
		while (true) {
			MutatorSettings.write(plan.settingsPath, {
				root: plan.dir,
				mutate: cfg.mutate,
				manifest: plan.manifestPath,
				exclude: exclude
			});
			Manifest.delete(plan.manifestPath);
			var check = Exec.run(plan.typeCheck.program, plan.typeCheck.args);
			if (check.code == 0)
				break;
			var output = (check.stderr + "\n" + check.stdout).trim();
			var found = CompilerErrors.inMutants(output);
			var fresh = [for (k in found.keys()) if (exclude.indexOf(k) < 0) k];
			if (fresh.length == 0)
				throw new Failure('the test build doesn\'t compile:\n$output');
			for (k in fresh) {
				exclude.push(k);
				reasons.set(k, found.get(k));
			}
		}
		var mutants = Manifest.read(plan.manifestPath);
		if (mutants == null)
			throw new Failure('the test build wrote no list of mutants: is ${cfg.hxml} a Haxe build?');
		return {mutants: mutants, reasons: reasons};
	}
}
