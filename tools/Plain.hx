import haxe.Json;
import haxe.io.Bytes;
import haxe.io.Path;
import hxmutate.runner.Exec;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
	The plain-code oracle: checks hxmutate's verdicts the slow, obvious way. For each mutant of
	`reports/mutation.json` it puts the replacement into a plain copy of the sources, builds with
	plain `haxe` (no hxmutate macro, no class path) and runs the tests. Then it compares statuses.
	With `--noop` it also compares the tests of the plain build with those of hxmutate's build with
	no mutant active.

	Run it from the folder that holds `src/` and `run.hxml`:

	    haxe tools/plain.hxml                         builds bin/plain.n
	    neko bin/plain.n PROJECT [PROJECT...] [options]

	It runs on Neko, as `Exec` needs, and stops a test run at hxmutate's own limit: the plain
	baseline x timeoutFactor + timeoutMS (`hxmutate.json`). `tools/plain-check.hxml` is the check.

	    --hxmutate      run hxmutate on each project first (writes its reports/mutation.json)
	    --noop          also compare the plain tests with hxmutate's build, no mutant active
	    --sample N      only N mutants, picked at random (with --seed S, default 1)
	    --only ID       only this mutant (any number of times)
	    --known FILE    mutants known to disagree: {"ID": "why, thread"} (default PROJECT/plain-known.json)
	    --keep          keep the scratch folder
	    --scratch DIR   scratch folder (default: the temp folder)

	Exit status 1 on any mismatch, 2 on a failure of the tool.
**/
class Plain {
	static var libDir = "";
	static var keep = false;
	static var scratchRoot = "";

	static function main() {
		try {
			var args = Sys.args();
			var projects = [];
			var o = {hxmutate: false, noop: false, sample: 0, seed: 1, only: [], known: null, scratch: null};
			var i = 0;
			function value(name:String):String {
				if (i + 1 >= args.length)
					throw '$name needs a value';
				return args[++i];
			}
			while (i < args.length) {
				switch args[i] {
					case "--hxmutate": o.hxmutate = true;
					case "--noop": o.noop = true;
					case "--keep": keep = true;
					case "--sample": o.sample = Std.parseInt(value("--sample"));
					case "--seed": o.seed = Std.parseInt(value("--seed"));
					case "--only": o.only.push(value("--only").replace("\r", ""));
					case "--known": o.known = value("--known");
					case "--scratch": o.scratch = value("--scratch");
					case a if (a.startsWith("--")): throw 'unknown option $a';
					case a: projects.push(a);
				}
				i++;
			}
			if (projects.length == 0)
				throw "name a project folder";
			libDir = Paths.norm(FileSystem.fullPath("."));
			if (!FileSystem.exists(libDir + "/src/hxmutate/Run.hx"))
				throw "run this from the folder that holds src/hxmutate";
			scratchRoot = Paths.norm(o.scratch != null ? o.scratch : Path.addTrailingSlash(tempDir()) + "hxmutate-plain-" + Std.int(Sys.time()));
			var bad = 0;
			for (p in [for (p in projects) Paths.norm(FileSystem.fullPath(p))])
				bad += project(p, o);
			Sys.setCwd(libDir);
			if (!keep)
				remove(scratchRoot);
			Sys.println(bad == 0 ? "plain: all agree" : 'plain: $bad problem(s)');
			Sys.exit(bad == 0 ? 0 : 1);
		} catch (e:String) {
			Sys.stderr().writeString("plain: " + e + "\n");
			Sys.exit(2);
		}
	}

	static function tempDir():String {
		for (v in ["TEMP", "TMP", "TMPDIR"]) {
			var t = Sys.getEnv(v);
			if (t != null && t != "")
				return t;
		}
		return "/tmp";
	}

	/** Checks one project; returns the number of problems. **/
	static function project(dir:String, o:Dynamic):Int {
		var name = Path.withoutDirectory(dir);
		Sys.println('== $name');
		if (o.hxmutate)
			runHxmutate(dir);
		var cfg:Dynamic = Json.parse(File.getContent(dir + "/hxmutate.json"));
		var hxml:String = cfg.hxml != null ? cfg.hxml : "test.hxml";
		var sub:String = cfg.dir != null ? cfg.dir : ".";
		if (cfg.run != null)
			throw '$name: "run" in hxmutate.json is not supported';
		var mutate:Array<String> = cfg.mutate != null ? cfg.mutate : ["src/**/*.hx"];
		var reportDir:String = cfg.reportDir != null ? cfg.reportDir : "reports";
		var reportFile = dir + "/" + reportDir + "/mutation.json";
		if (!FileSystem.exists(reportFile))
			throw '$name: $reportFile not found: run hxmutate first (or use --hxmutate)';
		var report:Dynamic = Json.parse(File.getContent(reportFile));
		var mutants:Array<Dynamic> = [];
		for (file in Reflect.fields(report.files))
			for (m in (Reflect.field(report.files, file).mutants : Array<Dynamic>)) {
				m.file = file;
				mutants.push(m);
			}
		// An --only id the report doesn't have is an error, not a silent drop.
		var only:Array<String> = o.only;
		var ids = new Map<String, Bool>();
		for (m in mutants)
			ids.set(m.id, true);
		var missing = [for (id in only) if (!ids.exists(id)) id];
		if (missing.length > 0)
			throw '$name: no mutant in $reportFile has the id ${missing.join(", ")}: after an edit a mutant\'s id may have changed; list them again with --list';

		var known:Dynamic = {};
		var knownFile = o.known != null ? o.known : dir + "/plain-known.json";
		if (FileSystem.exists(knownFile))
			known = Json.parse(File.getContent(knownFile));

		// A plain copy of the project.
		var copy = scratchRoot + "/" + name + "/" + name;
		remove(scratchRoot + "/" + name);
		copyDir(dir, copy, ["reports", ".hxmutate", "bin", "out", "dist"]);
		var runDir = Path.normalize(copy + "/" + sub);
		var run = parseHxml(runDir + "/" + hxml);

		var bad = 0;
		var base = plainRun(runDir, hxml, run, null);
		if (base.status != "Survived") {
			Sys.println('   the plain tests do not pass with no mutant (${base.status}):\n' + indent(base.output));
			return 1;
		}
		var settings = hxmutate.runner.Config.load(dir);
		var limit = base.seconds * settings.timeoutFactor + settings.timeoutMS / 1000;
		Sys.println('   plain baseline: ${fmt(base.seconds)}s, limit ${fmt(limit)}s');

		// hxmutate's manifest: ids to keys, written by the mutator in the plain copy's twin.
		var manifest = manifestOf(dir, copy, runDir, hxml, run, mutate);
		// A mutant that doesn't type-check is left out of a run's build (the ladder): the noop build leaves it out too.
		var notCompiled:Array<String> = [for (m in mutants) if (m.status == "CompileError") manifest.get(m.id).key];

		var skipped = 0;
		mutants = mutants.filter(m -> {
			if (m.status == "Ignored")
				skipped++;
			return m.status != "Ignored";
		});
		if (only.length > 0)
			mutants = mutants.filter(m -> only.indexOf(m.id) >= 0);
		if (o.sample > 0 && o.sample < mutants.length)
			mutants = sample(mutants, o.sample, o.seed);

		var tally = new Map<String, Int>();
		function count(k:String)
			tally.set(k, (tally.exists(k) ? tally.get(k) : 0) + 1);
		for (m in mutants) {
			var entry = manifest.get(m.id);
			var verdict = judge(copy, runDir, hxml, run, limit, m, entry);
			var known1:String = Reflect.field(known, m.id);
			var line = '${m.id}  ${m.file}:${m.location.start.line}:${m.location.start.column}  ${m.mutatorName}  hxmutate=${m.status} plain=${verdict.plain}';
			if (verdict.problem == null) {
				count(verdict.note == null ? "agree" : "reported");
				Sys.println("   ok        " + line + (verdict.note != null ? "  (" + verdict.note + ")" : ""));
			} else if (known1 != null) {
				count("known");
				Sys.println("   known     " + line + "  (" + verdict.problem + "; " + known1 + ")");
			} else {
				count("MISMATCH");
				bad++;
				Sys.println("   MISMATCH  " + line + "\n             " + verdict.problem);
			}
		}
		var parts = [for (k in tally.keys()) '${tally.get(k)} $k'];
		Sys.println('   ${mutants.length} compared (${parts.join(", ")}), $skipped Ignored left out');

		if (o.noop)
			bad += noop(dir, copy, runDir, hxml, run, mutate, base, notCompiled);
		return bad;
	}

	// ---- the verdict for one mutant

	static function judge(copy:String, runDir:String, hxml:String, run:Hxml, limit:Float, m:Dynamic, entry:Dynamic):{plain:String, problem:Null<String>, note:Null<String>} {
		var path = copy + "/" + m.file;
		if (!FileSystem.exists(path))
			return {plain: "-", problem: 'the report names ${m.file}, which is not in the project', note: null};
		var original = File.getBytes(path);
		var start = offset(original, m.location.start.line, m.location.start.column);
		var end = offset(original, m.location.end.line, m.location.end.column);
		if (start < 0 || end < start)
			return {plain: "-", problem: "the location is outside the file", note: null};
		var problem:String = null;
		if (entry == null) {
			problem = "the id is not in the manifest";
		} else {
			var k = entry.key.split("|");
			var ks = Std.parseInt(k[k.length - 4]), ke = Std.parseInt(k[k.length - 3]);
			if (ks != start || ke != end)
				problem = 'location ${m.location.start.line}:${m.location.start.column}-${m.location.end.line}:${m.location.end.column} is bytes $start-$end, but the key says $ks-$ke (${entry.key})';
			else if (k[k.length - 2] != m.mutatorName)
				problem = 'the key names mutator ${k[k.length - 2]}, the report ${m.mutatorName}';
			else if (entry.replacement != m.replacement)
				problem = "the manifest's replacement is not the report's";
		}
		// Use the key's span when the two disagree: the mutant is that code.
		var mutated = Bytes.alloc(original.length - (end - start) + Bytes.ofString(m.replacement).length);
		var rep = Bytes.ofString(m.replacement);
		mutated.blit(0, original, 0, start);
		mutated.blit(start, rep, 0, rep.length);
		mutated.blit(start + rep.length, original, end, original.length - end);
		File.saveBytes(path, mutated);
		var r = try plainRun(runDir, hxml, run, limit) catch (e:Dynamic) {
			File.saveBytes(path, original);
			throw e;
		}
		File.saveBytes(path, original);

		var a:String = m.status, b = r.status;
		var note:String = null;
		var ok = a == b || (a == "NoCoverage" && b == "Survived");
		if (!ok) {
			if (a == "NoCoverage" && b == "Killed")
				problem = (problem != null ? problem + "; " : "") + "hxmutate says no test reaches it, but a plain test fails";
			else if ((a == "Timeout" && b == "Killed") || (a == "Killed" && b == "Timeout"))
				note = "timeout on one side";
			else
				problem = (problem != null ? problem + "; " : "") + 'statuses differ: hxmutate $a, plain $b' + (b == "Killed" ? "" : "") + (r.output != "" && b == "CompileError" ? "\n" + indent(r.output, 6) : "");
		}
		return {plain: b, problem: problem, note: note};
	}

	/** A mutant's place: byte offset of LINE:COLUMN (both from 1), or -1. **/
	static function offset(b:Bytes, line:Int, column:Int):Int {
		var at = 0, l = 1;
		while (l < line) {
			var nl = -1;
			for (i in at...b.length)
				if (b.get(i) == 10) {
					nl = i;
					break;
				}
			if (nl < 0)
				return -1;
			at = nl + 1;
			l++;
		}
		var p = at + column - 1;
		return p <= b.length ? p : -1;
	}

	// ---- building and running

	static function plainRun(runDir:String, hxml:String, run:Hxml, limit:Null<Float>):{status:String, output:String, seconds:Float} {
		Sys.setCwd(runDir);
		var start = haxe.Timer.stamp();
		var hx = hxmlWithout(run);
		var built = Exec.run("haxe", run.target == "neko" ? [hx] : ["--no-output", hxml]);
		if (built.code != 0)
			return {status: "CompileError", output: (built.stderr + built.stdout).trim(), seconds: 0};
		var t = tests(runDir, hxml, run, limit);
		return {status: t.timedOut ? "Timeout" : (t.code == 0 ? "Survived" : "Killed"), output: t.output, seconds: haxe.Timer.stamp() - start};
	}

	/** Runs the tests of a project that built: an interp hxml runs by being built again, a Neko one by its commands. **/
	static function tests(runDir:String, hxml:String, run:Hxml, limit:Null<Float>):{code:Null<Int>, timedOut:Bool, output:String} {
		var cmds = run.target == "neko" ? run.cmds : [{program: "haxe", args: [hxml]}];
		var out = "", spent = 0.0;
		for (c in cmds) {
			var r = Exec.run(c.program, c.args, limit == null ? null : Math.max(0.001, limit - spent));
			spent += r.seconds;
			out += r.stdout + r.stderr;
			if (r.timedOut)
				return {code: null, timedOut: true, output: out};
			if (r.code != 0)
				return {code: r.code, timedOut: false, output: out};
		}
		return {code: 0, timedOut: false, output: out};
	}

	/** The hxml with no --cmd lines, written beside it, for a Neko build (the build, then the commands). **/
	static function hxmlWithout(run:Hxml):String {
		var name = "plain-build.hxml";
		File.saveContent(name, run.build);
		return name;
	}

	static function parseHxml(path:String):Hxml {
		var h:Hxml = {target: "", cmds: [], build: ""};
		var build = [];
		var n = 0;
		for (raw in File.getContent(path).split("\n")) {
			n++;
			var line = raw.trim();
			if (line == "" || line.startsWith("#"))
				continue;
			if (line.endsWith(".hxml"))
				throw '$path:$n: an included hxml is not supported';
			if (line.startsWith("--cmd ") || line.startsWith("-cmd ")) {
				var parts = splitCommand(line.substr(line.indexOf(" ") + 1).trim());
				h.cmds.push({program: parts[0], args: parts.slice(1)});
				continue;
			}
			if (line.startsWith("--next") || line.startsWith("--each") || line.startsWith("--connect"))
				throw '$path:$n: $line is not supported';
			if (line == "--interp")
				h.target = "interp";
			else if (line.startsWith("-neko ")) {
				h.target = "neko";
				if (h.cmds.length == 0)
					h.neko = line.substr(6).trim();
			}
			build.push(line);
		}
		if (h.target == "")
			throw '$path: needs --interp or -neko';
		if (h.target == "neko" && h.cmds.length == 0 && h.neko != null)
			h.cmds.push({program: "neko", args: [h.neko]});
		h.build = build.join("\n") + "\n";
		return h;
	}

	static function splitCommand(s:String):Array<String> {
		var out = [], cur = new StringBuf(), quoted = false, any = false;
		for (i in 0...s.length) {
			var c = s.charAt(i);
			if (c == '"') {
				quoted = !quoted;
				any = true;
			} else if (c == " " && !quoted) {
				if (any || cur.length > 0)
					out.push(cur.toString());
				cur = new StringBuf();
				any = false;
			} else
				cur.add(c);
		}
		if (any || cur.length > 0)
			out.push(cur.toString());
		return out;
	}

	// ---- hxmutate's side

	/** `haxelib run hxmutate` on a project: builds run.n, then runs it as haxelib would. **/
	static function runHxmutate(dir:String) {
		Sys.setCwd(libDir);
		if (FileSystem.exists("run.n"))
			FileSystem.deleteFile("run.n");
		var b = Exec.run("haxe", ["run.hxml"]);
		if (b.code != 0)
			throw "haxe run.hxml failed:\n" + b.stderr + b.stdout;
		Sys.putEnv("HAXELIB_RUN", "1");
		var r = Exec.run("neko", ["run.n", dir]);
		Sys.putEnv("HAXELIB_RUN", "0");
		Sys.println("   hxmutate ran: exit " + r.code + ", " + fmt(r.seconds) + "s");
		if (r.code == null || r.code > 1)
			throw "hxmutate failed:\n" + r.stdout + r.stderr;
	}

	/** Runs the mutator over a copy of the project (it finds every mutant, none left out); id => manifest entry. **/
	static function manifestOf(dir:String, copy:String, runDir:String, hxml:String, run:Hxml, mutate:Array<String>):Map<String, Dynamic> {
		var work = scratchRoot + "/manifest";
		remove(work);
		FileSystem.createDirectory(work);
		var settings = work + "/settings.json";
		var manifest = work + "/mutants.json";
		File.saveContent(settings, Json.stringify({root: copy, mutate: mutate, manifest: manifest, exclude: []}));
		var r = instrumented(runDir, hxml, run, settings);
		if (!FileSystem.exists(manifest))
			throw "the mutator wrote no manifest:\n" + r.output;
		var data:Dynamic = Json.parse(File.getContent(manifest));
		var map = new Map<String, Dynamic>();
		for (m in (data.mutants : Array<Dynamic>))
			map.set(m.id, m);
		return map;
	}

	/** Type-checks with hxmutate's macros (the way `Plan` does), so the mutator writes its manifest. **/
	static function instrumented(runDir:String, hxml:String, run:Hxml, settings:String) {
		Sys.setCwd(runDir);
		Sys.putEnv("HXMUTATE_ACTIVE", "");
		var macros = ["-cp", libDir + "/src", "-D", "hxmutate_settings=" + settings, "--macro", "hxmutate.Mutator.apply()", "--macro", "hxmutate.UtestHook.install()"];
		var r = Exec.run("haxe", macros.concat(run.target == "neko" ? [hxmlWithout(run)] : ["--no-output", hxml]));
		return {code: r.code, output: (r.stderr + r.stdout).trim()};
	}

	// ---- no mutant, no change

	static function noop(dir:String, copy:String, runDir:String, hxml:String, run:Hxml, mutate:Array<String>, base:Dynamic, exclude:Array<String>):Int {
		var work = scratchRoot + "/noop";
		remove(work);
		FileSystem.createDirectory(work);
		var settings = work + "/settings.json";
		File.saveContent(settings, Json.stringify({root: copy, mutate: mutate, manifest: work + "/mutants.json", exclude: exclude}));
		// Output of the tests: for interp the build run is the test run, so take both from one call.
		var plainOut = outputOf(runDir, hxml, run, null);
		var inst = outputOf(runDir, hxml, run, settings);
		var bad = 0;
		if (plainOut.code != inst.code) {
			Sys.println('   NOOP MISMATCH  exit status: plain ${plainOut.code}, hxmutate build ${inst.code}');
			bad++;
		}
		var a = normal(plainOut.output), b = normal(inst.output);
		if (a != b) {
			Sys.println("   NOOP MISMATCH  stdout differs:");
			Sys.println(diff(a, b));
			bad++;
		}
		if (bad == 0)
			Sys.println('   noop: same exit status (${plainOut.code}) and output (${a.split("\n").length} lines)');
		return bad;
	}

	static function outputOf(runDir:String, hxml:String, run:Hxml, settings:Null<String>):{code:Null<Int>, output:String} {
		Sys.setCwd(runDir);
		var out = "";
		if (settings == null) {
			if (run.target == "neko") {
				var b = Exec.run("haxe", [hxmlWithout(run)]);
				if (b.code != 0)
					return {code: b.code, output: b.stdout + b.stderr};
			}
			var t = tests(runDir, hxml, run, null);
			return {code: t.code, output: t.output};
		}
		Sys.putEnv("HXMUTATE_ACTIVE", "");
		var macros = ["-cp", libDir + "/src", "-D", "hxmutate_settings=" + settings, "--macro", "hxmutate.Mutator.apply()", "--macro", "hxmutate.UtestHook.install()"];
		if (run.target == "neko") {
			var b = Exec.run("haxe", macros.concat([hxmlWithout(run)]));
			if (b.code != 0)
				return {code: b.code, output: b.stdout + b.stderr};
			var t = tests(runDir, hxml, run, null);
			return {code: t.code, output: t.output};
		}
		// The interpreter: the build is the run. The mutator's own output (none expected) is part of it.
		var r = Exec.run("haxe", macros.concat([hxml]));
		return {code: r.code, output: r.stdout + r.stderr};
	}

	/** The output with timings made alike, and the line endings. **/
	static function normal(s:String):String {
		var t = ~/([0-9]+(\.[0-9]+)?\s*(ms|milliseconds|seconds|secs|s)\b|(time|took)[: ]+[0-9.]+)/gi;
		return [for (l in s.split("\r").join("").split("\n")) t.replace(l.rtrim(), "<time>")].join("\n").trim();
	}

	static function diff(a:String, b:String):String {
		var x = a.split("\n"), y = b.split("\n");
		var out = [];
		for (i in 0...Std.int(Math.max(x.length, y.length))) {
			var p = i < x.length ? x[i] : "", q = i < y.length ? y[i] : "";
			if (p != q)
				out.push('      line ${i + 1}: plain   | $p\n      ${StringTools.lpad("", " ", 6 + Std.string(i + 1).length)}  hxmutate| $q');
		}
		return out.slice(0, 12).join("\n");
	}

	// ---- small helpers

	/** `n` mutants picked at random with a fixed seed (a linear congruential generator, so every target picks alike). **/
	static function sample(all:Array<Dynamic>, n:Int, seed:Int):Array<Dynamic> {
		// The modulus is a Float: 2147483648 doesn't fit an Int. A negative seed wraps to a positive state.
		var m = 2147483648.0;
		var state:Float = ((seed % m) + m) % m;
		function next():Float {
			state = (state * 1103515245 + 12345) % m;
			return state / m;
		}
		var a = all.copy();
		for (i in 0...a.length) {
			var j = i + Std.int(next() * (a.length - i));
			var t = a[i];
			a[i] = a[j];
			a[j] = t;
		}
		return a.slice(0, n);
	}

	static function fmt(f:Float):String
		return Std.string(Math.round(f * 10) / 10);

	static function indent(s:String, n = 6):String {
		var pad = StringTools.lpad("", " ", n);
		return [for (l in s.split("\n").slice(0, 12)) pad + l].join("\n");
	}

	static function copyDir(from:String, to:String, skip:Array<String>) {
		FileSystem.createDirectory(to);
		for (n in FileSystem.readDirectory(from)) {
			if (skip.indexOf(n) >= 0)
				continue;
			var p = from + "/" + n;
			if (FileSystem.isDirectory(p))
				copyDir(p, to + "/" + n, []);
			else
				File.copy(p, to + "/" + n);
		}
	}

	static function remove(p:String) {
		if (!FileSystem.exists(p))
			return;
		if (!FileSystem.isDirectory(p)) {
			FileSystem.deleteFile(p);
			return;
		}
		for (n in FileSystem.readDirectory(p))
			remove(p + "/" + n);
		FileSystem.deleteDirectory(p);
	}
}

private typedef Hxml = {
	target:String,
	cmds:Array<{program:String, args:Array<String>}>,
	build:String,
	?neko:String
}

private class Paths {
	public static function norm(p:String):String
		return Path.removeTrailingSlashes(p.replace("\\", "/"));
}
