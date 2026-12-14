package hxmutate.runner;

import hxmutate.Manifest.ManifestData;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.Manifest.ManifestFile;
import hxmutate.runner.Build.Built;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Load.Loaded;
import hxmutate.runner.Plan.PlanData;
import hxmutate.runner.Report.MutantResult;
import hxmutate.runner.Selection.Selected;

/** One test build of a run (`builds.md`) and what the run learns of it. A project with no `builds` has one, with no name. **/
typedef Session = {
	/** The build's name; null for a project of one build, where nothing carries a name. **/
	name:Null<String>,
	/** The settings of this build alone (`Config.expand`). **/
	cfg:Settings,
	plan:PlanData,
	/** The mutants this build compiles, as it built them. **/
	built:Built,
	compiled:Null<ManifestData>,
	?coverage:String,
	?baselineSeconds:Float,
	?reached:Map<String, Bool>,
	?selected:Selected,
	?load:Loaded,
	/** The results of the runs of this build: its mutants less those an earlier build had killed. **/
	?results:Array<MutantResult>
}

/**
	Several builds in one report (`builds.md`): the mutants of every build as one list, a build's name in the
	names of its tests, and one status from the statuses the builds gave a mutant. The builds are tried in order, and a
	mutant that a build kills is not run in the ones after it.
**/
class Builds {
	/** The statuses from the one that wins to the one that loses: a mutant has the first that any build gave it. **/
	static final order = ["Killed", "Timeout", "Survived", "NoCoverage", "Ignored", "CompileError"];

	public static function rank(status:String):Int {
		var i = order.indexOf(status);
		return i < 0 ? order.length : i;
	}

	/** A test's name in the report: with several builds, the build's name and a colon first. **/
	public static function named(build:Null<String>, test:String):String {
		return build == null ? test : build + ":" + test;
	}

	/** The mutants of all the builds as one list, in the order of one build's manifest: by file, then position. A mutant is left out in the list only if every build that has it left it out. **/
	public static function union(sessions:Array<Session>):Built {
		if (sessions.length == 1)
			return sessions[0].built;
		var mutants:Array<ManifestEntry> = [];
		var at = new Map<String, Int>();
		var reasons = new Map<String, String>();
		for (s in sessions) {
			for (k in s.built.reasons.keys())
				if (!reasons.exists(k))
					reasons.set(k, s.built.reasons.get(k));
			for (m in s.built.mutants) {
				var i = at.get(m.id);
				if (i == null) {
					at.set(m.id, mutants.length);
					mutants.push(m);
				} else if (mutants[i].excluded && !m.excluded) {
					mutants[i] = m;
				}
			}
		}
		var place = new Map<String, Int>();
		for (i in 0...mutants.length)
			place.set(mutants[i].id, i);
		mutants.sort((a, b) -> {
			if (a.file != b.file)
				return a.file < b.file ? -1 : 1;
			var x = a.location.start, y = b.location.start;
			if (x.line != y.line)
				return x.line - y.line;
			if (x.column != y.column)
				return x.column - y.column;
			var p = a.location.end, q = b.location.end;
			if (p.line != q.line)
				return p.line - q.line;
			if (p.column != q.column)
				return p.column - q.column;
			return place.get(a.id) - place.get(b.id);
		});
		return {mutants: mutants, reasons: reasons};
	}

	/** Every source file any build compiled, each once. **/
	public static function files(sessions:Array<Session>):Array<ManifestFile> {
		var seen = new Map<String, Bool>();
		var out:Array<ManifestFile> = [];
		for (s in sessions)
			if (s.compiled != null && s.compiled.files != null)
				for (f in s.compiled.files)
					if (!seen.exists(f.file)) {
						seen.set(f.file, true);
						out.push(f);
					}
		out.sort((a, b) -> a.file < b.file ? -1 : a.file > b.file ? 1 : 0);
		return out;
	}

	/** The mutants of `built` that `ids` name. **/
	public static function only(built:Built, ids:Map<String, Bool>):Built {
		return {mutants: [for (m in built.mutants) if (ids.exists(m.id)) m], reasons: built.reasons};
	}

	/** The mutants of `built` that the earlier builds have not killed (`killed`, ids): the ones this build has to run. **/
	public static function notKilled(built:Built, killed:Map<String, Bool>):Built {
		return {mutants: [for (m in built.mutants) if (!killed.exists(m.id)) m], reasons: built.reasons};
	}

	/** Records the ids this build killed in `killed`. **/
	public static function addKilled(s:Session, killed:Map<String, Bool>):Void {
		if (s.results != null)
			for (r in s.results)
				if (r.status == "Killed")
					killed.set(r.id, true);
	}

	/**
		Whether the run of mutant `id` in build `s` is still to do: the build compiles it, it wasn't left out of it,
		the baseline reached it (when it says), and nothing says to leave it out (`ignores`, `ignoreStatic`).
	**/
	public static function runs(s:Session, m:ManifestEntry, ?ignores:Map<String, String>):Bool {
		if (m.excluded || (ignores != null && ignores.exists(m.id)))
			return false;
		if (s.reached != null && !s.reached.exists(m.id))
			return false;
		var c = s.selected == null ? null : s.selected.choices.get(m.id);
		return !(c != null && c.ignored);
	}

	/**
		One result for each mutant of `union`, in its order: the best status any build gave it (a build that
		had no result for it, because an earlier build had killed it, gave none), that build's reason, time and
		`killedBy`, and with `perTest` the tests of every build that reach it, `coveredBy`.
	**/
	public static function merge(union:Built, sessions:Array<Session>):Array<MutantResult> {
		var byBuild = [for (s in sessions) {
			var m = new Map<String, MutantResult>();
			if (s.results != null)
				for (r in s.results)
					m.set(r.id, r);
			m;
		}];
		var perTest = Lambda.exists(sessions, s -> s.selected != null);
		var out:Array<MutantResult> = [];
		for (m in union.mutants) {
			var best:Null<MutantResult> = null, from = -1;
			for (i in 0...sessions.length) {
				var r = byBuild[i].get(m.id);
				if (r != null && (best == null || rank(r.status) < rank(best.status))) {
					best = r;
					from = i;
				}
			}
			if (best == null)
				throw new hxmutate.Failure('no build gave the mutant ${m.id} a result');
			var r:MutantResult = {
				id: best.id,
				file: best.file,
				mutatorName: best.mutatorName,
				replacement: best.replacement,
				location: best.location,
				status: best.status
			};
			if (best.statusReason != null)
				r.statusReason = best.statusReason;
			if (best.duration != null)
				r.duration = best.duration;
			if (best.killedBy != null)
				r.killedBy = [for (t in best.killedBy) named(sessions[from].name, t)];
			if (perTest) {
				var covered:Array<String> = [];
				for (s in sessions) {
					var c = s.selected == null ? null : s.selected.choices.get(m.id);
					if (c != null)
						for (t in c.reachedBy)
							covered.push(named(s.name, t));
				}
				r.coveredBy = covered;
			}
			out.push(r);
		}
		return out;
	}
}
