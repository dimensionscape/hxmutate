package hxmutate.runner;

import hxmutate.Manifest.ManifestEntry;
import hxmutate.runner.CoverageFile.CoverageData;

/** Which mutants the baseline reached: the coverage file's build indices, turned into ids through the manifest. **/
class Reach {
	/** The ids of the mutants whose code was run, in a test or outside any (`coverage.md`, "Reached"). **/
	public static function reached(mutants:Array<ManifestEntry>, data:CoverageData):Map<String, Bool> {
		var marked = new Map<Int, Bool>();
		for (i in data.outside)
			marked.set(i, true);
		for (t in data.tests)
			for (i in t.marks)
				marked.set(i, true);
		var ids = new Map<String, Bool>();
		for (m in mutants)
			if (!m.excluded && marked.exists(m.index))
				ids.set(m.id, true);
		return ids;
	}
}
