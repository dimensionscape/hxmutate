package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.Manifest;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.MutatorSettings;
import hxmutate.runner.CompilerErrors.CompilerError;
import hxmutate.runner.CompilerErrors.Place;
import hxmutate.runner.Config.Settings;
import hxmutate.runner.Plan.PlanData;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** What the build gave: every mutant, and why the ones that were left out were. **/
typedef Built = {
	mutants:Array<ManifestEntry>,
	/** Mutant key => the compiler's message, for the mutants left out. **/
	reasons:Map<String, String>
}

private typedef Range = {
	first:Int,
	last:Int
}

/**
	Builds the tests with every mutant in them and leaves out the mutants that don't type-check:
	write the settings, run the compiler, read its errors, leave out what they point to, and try
	again until it types. Haxe often reports a mutant's error somewhere else, so there are rungs
	(`design.md`, section 4, "Type safety: a ladder"; `hxmutate.md`, "Type safety"):

	1. an error at a mutant's own position leaves out that mutant;
	2. an error anywhere else leaves out the mutants of the function it is in;
	3. an error in no function that has mutants leaves out the mutants of the first file with
	   mutants that its lines name (a macro that fails on a mutated argument says where it was called from);
	3b. an hxcpp build compiles the C++ too: a C++ error in a generated file leaves out the mutants of
	   the Haxe file it was made from (`CppErrors`);
	4. anything else: build once with no mutant. If that fails the project's own code is wrong; if it
	   passes a mutant did it and the compiler doesn't say which. Both stop the run.

	Every pass leaves out at least one mutant or stops, so the loop ends.
**/
class Build {
	/** The longest message kept as a mutant's `statusReason`. **/
	static inline var MAX_REASON = 300;

	/**
		Seconds an hxcpp build may print nothing after a C++ error before it is stopped as failed. hxcpp
		4.3.2's build tool deadlocks on Linux after a C++ error in a parallel cold build, and never
		exits; the errors it printed are all there is of the build.
	**/
	public static var silentAfterCppError = 30.0;

	var plan:PlanData;
	var cfg:Settings;
	var exclude:Array<String> = [];
	var reasons = new Map<String, String>();
	var left = new Map<String, Bool>();
	var ranges = new Map<String, Array<Range>>();

	public static function run(plan:PlanData, cfg:Settings):Built {
		return new Build(plan, cfg).build();
	}

	function new(plan:PlanData, cfg:Settings) {
		this.plan = plan;
		this.cfg = cfg;
	}

	function build():Built {
		while (true) {
			var check = typeCheck(cfg.mutate);
			if (check.ok)
				break;
			var entries = Manifest.read(plan.manifestPath);
			var errors = CompilerErrors.parse(check.output);
			var before = exclude.length;
			// The narrow answers first: an error a mutant left can bring others after it (a variable's type
			// changes), and those may go once the mutant is out. Whole functions and files go only when the
			// narrow answers had nothing to leave out.
			for (e in errors)
				narrow(e, entries);
			if (exclude.length == before)
				for (e in errors)
					wide(e, entries);
			if (exclude.length == before)
				cpp(check.output, entries);
			if (exclude.length == before)
				giveUp(check.output);
		}
		var mutants = Manifest.read(plan.manifestPath);
		if (mutants == null)
			throw new Failure('the test build wrote no list of mutants: is ${cfg.hxml != null ? cfg.hxml : "the Lime project"} a Haxe build?');
		return {mutants: mutants, reasons: reasons};
	}

	function typeCheck(mutate:Array<String>):{ok:Bool, output:String} {
		MutatorSettings.write(plan.settingsPath, {
			root: plan.dir,
			mutate: mutate,
			manifest: plan.manifestPath,
			exclude: exclude,
			excludedMutators: cfg.excludedMutators,
			includedMutators: cfg.includedMutators
		});
		Manifest.delete(plan.manifestPath);
		var hung = plan.cppDir == null ? null : {seconds: silentAfterCppError, isError: isCppError};
		var r = Exec.run(plan.typeCheck.program, plan.typeCheck.args, null, null, Setup.environment(plan.env), hung);
		return {ok: r.code == 0, output: CompilerErrors.plain((r.stderr + "\n" + r.stdout).trim())};
	}

	/** Whether a line of an hxcpp build's output is its own error or one of the C++ compiler's. **/
	static function isCppError(line:String):Bool {
		return line.startsWith("Error:") || CppErrors.lines(line).length > 0;
	}

	/** Rung 4: the compiler named nothing to leave out. **/
	function giveUp(output:String):Void {
		var bare = typeCheck([]);
		if (!bare.ok)
			throw new Failure('the test build doesn\'t compile:\n${shown(bare.output)}');
		throw new Failure('a mutant breaks the test build and the compiler doesn\'t say which:\n${shown(output)}');
	}

	/** What to show of a failed build: for hxcpp the compiler's errors, not the list of every file it compiled. **/
	function shown(output:String):String {
		if (plan.cppDir == null)
			return output;
		var haxeError = ~/^\s*(Error|Called from)\b|: characters? \d|: lines \d/;
		var errors = [for (l in output.split("\n")) if (haxeError.match(l)) l.trim()].concat(CppErrors.lines(output));
		return errors.length == 0 ? output.split("\n").slice(-40).join("\n") : errors.join("\n");
	}

	/**
		Rung 3b: C++ errors in files hxcpp made from Haxe files with mutants leave out all the mutants of
		each such file (the mutant that breaks the C++ is in the function the error is in, but the C++
		can name a line, not a mutant). The first message for a file is its reason.
	**/
	function cpp(output:String, entries:Null<Array<ManifestEntry>>):Void {
		if (plan.cppDir == null || entries == null)
			return;
		var live = live(entries);
		for (e in CppErrors.parse(output, plan.cppDir)) {
			if (e.file == null)
				continue;
			var from = CppErrors.origin(plan.cppDir, e.file, e.line);
			if (from == null)
				continue;
			var files:Array<String> = [];
			for (m in live)
				if ((m.file == from.file || m.file.endsWith("/" + from.file)) && files.indexOf(m.file) < 0)
					files.push(m.file);
			if (files.length > 1) {
				// Two files with the same name in different folders: the one with a function of the class.
				var type = CppErrors.haxeType(from.type) + ".";
				var own = [for (f in files) if (Lambda.exists(live, m -> m.file == f && inType(m, type))) f];
				if (own.length > 0)
					files = own;
			}
			for (f in files)
				leaveOut([for (m in live) if (m.file == f) m.key], reason(e.message, f, from.line));
		}
	}

	static function inType(m:ManifestEntry, prefix:String):Bool {
		var fn:Dynamic = Reflect.field(m, "function");
		return fn != null && Std.isOfType(fn.name, String) && StringTools.startsWith(fn.name, prefix);
	}

	/**
		The narrow rungs: an error at a mutant leaves out that mutant, and one on a line a mutant's code
		spans (an operand it kept) leaves out the mutants of the smallest such place.
	**/
	function narrow(e:CompilerError, entries:Null<Array<ManifestEntry>>):Void {
		if (e.key != null) {
			leaveOut([e.key], e.message);
			return;
		}
		if (entries == null || e.at == null)
			return;
		var f = project(e.at.file);
		var around = [for (m in live(entries)) if (m.file == f && m.location.start.line <= e.at.line && e.at.line <= m.location.end.line) m];
		if (around.length == 0)
			return;
		var least = Lambda.fold(around, (m, best) -> Std.int(Math.min(best, m.location.end.line - m.location.start.line)), 1 << 30);
		leaveOut([for (m in around) if (m.location.end.line - m.location.start.line == least) m.key], reason(e.message, f, e.at.line));
	}

	function live(entries:Array<ManifestEntry>):Array<ManifestEntry> {
		return [for (m in entries) if (!m.excluded && !left.exists(m.key)) m];
	}

	/** The wide rungs, when no narrow one applied: the function the error is in, else the first file with mutants it names. **/
	function wide(e:CompilerError, entries:Null<Array<ManifestEntry>>):Void {
		if (entries == null)
			return;
		var live = live(entries);
		if (e.at != null) {
			var f = project(e.at.file);
			var inFunction = [for (m in live) if (m.file == f && contains(m, e.at.line)) m.key];
			if (inFunction.length > 0) {
				leaveOut(inFunction, reason(e.message, f, e.at.line));
				return;
			}
		}
		var named = e.at == null ? e.trace : [e.at].concat(e.trace);
		for (p in named) {
			var f = project(p.file);
			var inFile = [for (m in live) if (m.file == f) m.key];
			if (inFile.length > 0) {
				leaveOut(inFile, reason(e.message, f, p.line));
				return;
			}
		}
	}

	function leaveOut(keys:Array<String>, why:String):Void {
		for (k in keys) {
			if (left.exists(k))
				continue;
			left.set(k, true);
			exclude.push(k);
			reasons.set(k, why);
		}
	}

	static function reason(message:String, file:String, line:Int):String {
		var m = message.length > MAX_REASON ? message.substr(0, MAX_REASON) + "..." : message;
		return line > 0 ? '$m (at $file:$line)' : '$m (at $file)';
	}

	/**
		A file as the compiler names it, written the way the manifest does: relative to the project, forward
		slashes. The compiler names a file relative to the folder it runs in, `dir` (`../../src/Calc.hx` for a
		`-cp ../../src`), so a relative name is first taken from there.
	**/
	function project(file:String):String {
		var f = file.replace("\\", "/");
		if (!haxe.io.Path.isAbsolute(f))
			f = haxe.io.Path.normalize(plan.runDir + "/" + f);
		var root = plan.dir.endsWith("/") ? plan.dir : plan.dir + "/";
		if (f.startsWith(root))
			return f.substr(root.length);
		// Windows names the same folder with any case.
		if (Sys.systemName() == "Windows" && f.toLowerCase().startsWith(root.toLowerCase()))
			return f.substr(root.length);
		return f;
	}

	/**
		Whether the function of mutant `m` has `line`. The manifest names the function when the mutator
		knows it (`"function": {"name": ..., "first": LINE, "last": LINE}`, see `docs/formats.md`); else
		the function around the mutant is found in the source text.
	**/
	function contains(m:ManifestEntry, line:Int):Bool {
		var fn:Dynamic = Reflect.field(m, "function");
		if (fn != null && Std.isOfType(fn.first, Int) && Std.isOfType(fn.last, Int))
			return line >= fn.first && line <= fn.last;
		var at = m.location.start.line;
		for (r in functionsOf(m.file))
			if (at >= r.first && at <= r.last)
				return line >= r.first && line <= r.last;
		return false;
	}

	function functionsOf(file:String):Array<Range> {
		var found = ranges.get(file);
		if (found == null) {
			var path = plan.dir + "/" + file;
			found = FileSystem.exists(path) ? Functions.scan(File.getContent(path)) : [];
			ranges.set(file, found);
		}
		return found;
	}
}

/**
	The lines of the functions that have a braced body in Haxe source text, outermost only (a function
	inside another is part of it): a rough scan for when the manifest doesn't say.
**/
private class Functions {
	var s:String;
	var n:Int;
	var i = 0;
	var line = 1;

	public static function scan(text:String):Array<Range> {
		return new Functions(text).all();
	}

	function new(text:String) {
		s = text;
		n = text.length;
	}

	function at(k:Int):Int {
		return k < n ? s.charCodeAt(k) : -1;
	}

	function step():Void {
		if (at(i) == "\n".code)
			line++;
		i++;
	}

	function word(c:Int):Bool {
		return (c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code) || c == "_".code;
	}

	/** Skips a comment or a string at `i`. **/
	function literal():Bool {
		var c = at(i);
		if (c == "/".code && at(i + 1) == "/".code) {
			while (i < n && at(i) != "\n".code)
				i++;
			return true;
		}
		if (c == "/".code && at(i + 1) == "*".code) {
			step();
			step();
			while (i < n && !(at(i) == "*".code && at(i + 1) == "/".code))
				step();
			if (i < n) {
				step();
				step();
			}
			return true;
		}
		if (c == "\"".code || c == "'".code) {
			step();
			while (i < n && at(i) != c) {
				if (at(i) == "\\".code)
					step();
				if (i < n)
					step();
			}
			if (i < n)
				step();
			return true;
		}
		return false;
	}

	/** From an opening bracket at `i` to just after its closing one. **/
	function balanced(open:Int, close:Int):Void {
		var depth = 0;
		while (i < n) {
			if (literal())
				continue;
			var c = at(i);
			if (c == open)
				depth++;
			else if (c == close)
				depth--;
			step();
			if (depth == 0)
				return;
		}
	}

	function blank():Void {
		while (i < n) {
			if (literal())
				continue;
			var c = at(i);
			if (c != " ".code && c != "\t".code && c != "\n".code && c != "\r".code)
				return;
			step();
		}
	}

	/** After `function`: to the `{` of its body, or false when it has none or it is not braced. **/
	function body():Bool {
		while (i < n && at(i) != "(".code) {
			if (at(i) == ";".code || at(i) == "{".code)
				return false;
			if (!literal())
				step();
		}
		if (i >= n)
			return false;
		balanced("(".code, ")".code);
		blank();
		if (at(i) == ":".code) {
			step();
			// the return type: an anonymous structure in it has braces too
			var prev = ":".code;
			while (i < n) {
				if (literal())
					continue;
				var c = at(i);
				if (c == ";".code || c == "=".code && at(i + 1) != ">".code)
					return false;
				if (c == "{".code) {
					var inType = prev == ":".code || prev == "<".code || prev == ",".code || prev == "(".code || prev == "&".code
						|| (prev == ">".code && at(i - 2) == "-".code);
					if (!inType)
						return true;
					balanced("{".code, "}".code);
					prev = "}".code;
					continue;
				}
				if (c != " ".code && c != "\t".code && c != "\n".code && c != "\r".code)
					prev = c;
				step();
			}
			return false;
		}
		return at(i) == "{".code;
	}

	function all():Array<Range> {
		var out:Array<Range> = [];
		while (i < n) {
			if (literal())
				continue;
			if (at(i) == "f".code && s.substr(i, 8) == "function" && !word(at(i - 1)) && !word(at(i + 8))) {
				var first = line;
				i += 8;
				if (body()) {
					balanced("{".code, "}".code);
					out.push({first: first, last: line});
				}
				continue;
			}
			step();
		}
		return out;
	}
}
