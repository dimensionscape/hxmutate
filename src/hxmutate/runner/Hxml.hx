<<<<<<< yours
package hxmutate.runner;

import hxmutate.Failure;
import sys.io.File;

using StringTools;

/** One line of an hxml: an option and what follows it. **/
typedef HxmlLine = {
	file:String,
	number:Int,
	option:String,
	value:String
}

/** What the hxml says about running the tests (hxmutate.md, "Targets"). **/
typedef Analysis = {
	/** The file `-neko` writes, when the build is a Neko program that is kept; else null. **/
	neko:Null<String>,
	/** The file `-js` writes, when the build is JS that is kept; else null. It runs on Node (`Js`). **/
	js:Null<String>,
	/** The `--cmd` lines, in order, as written. **/
	cmds:Array<String>,
	/** The hxml without its `--cmd` lines: what builds the Neko program once. **/
	build:String
}

/** Reads an hxml: what the target is, which commands run the tests. **/
class Hxml {
	static final otherTargets = ["-cpp", "--cpp", "-hl", "--hl", "-java", "--java", "-jvm", "--jvm", "-cs", "--cs", "-php", "--php", "-python", "--python", "-lua", "--lua", "-swf", "--swf", "-as3", "--as3", "-cppia", "--cppia"];

	/** The lines of `text`; blank lines and `#` comments are left out. **/
	public static function parse(text:String, file:String):Array<HxmlLine> {
		var lines = [];
		var n = 0;
		for (raw in text.split("\n")) {
			n++;
			var l = raw.trim();
			if (l == "" || l.startsWith("#"))
				continue;
			var at = l.indexOf(" ");
			var tab = l.indexOf("\t");
			if (at < 0 || (tab >= 0 && tab < at))
				at = tab;
			lines.push({
				file: file,
				number: n,
				option: at < 0 ? l : l.substr(0, at),
				value: at < 0 ? "" : l.substr(at + 1).trim()
			});
		}
		return lines;
	}

	/** Reads the hxml at `path` (as written, so it names itself in errors) with the hxml files it includes put in place. **/
	public static function read(path:String, ?from:String, ?seen:Array<String>):Array<HxmlLine> {
		var full = from == null ? path : from + "/" + path;
		if (seen == null)
			seen = [];
		if (seen.indexOf(full) >= 0)
			throw new Failure('$path includes itself');
		seen.push(full);
		var text = try File.getContent(full) catch (e:Dynamic) throw new Failure('can\'t read $path: $e');
		var lines = [];
		for (l in parse(text, path)) {
			if (l.option.endsWith(".hxml") && !l.option.startsWith("-") && l.value == "")
				lines = lines.concat(read(l.option, from, seen));
			else
				lines.push(l);
		}
		seen.pop();
		return lines;
	}

	/** Decides how the tests are built and run, or says why they can't be. **/
	public static function analyse(lines:Array<HxmlLine>):Analysis {
		var neko:Null<String> = null;
		var js:Null<String> = null;
		var cmds = [];
		var build = [];
		for (l in lines) {
			var where = l.file + ":" + l.number + ": ";
			switch l.option {
				case "--next", "--each":
					throw new Failure(where + l.option + " puts the tests in another section than the mutants: use one section");
				case "--connect":
					throw new Failure(where + "--connect: a compilation server keeps typed code from an earlier build, without the mutants");
				case "-cmd", "--cmd":
					cmds.push(l.value);
					continue;
				case "-neko", "--neko":
					neko = l.value;
				case "-js", "--js":
					js = l.value;
				case o if (otherTargets.indexOf(o) >= 0):
					throw new Failure(where + o + ": only the Neko (-neko FILE) and JS (-js FILE) targets are supported, besides --interp and --run");
				case _:
			}
			build.push(l.option + (l.value == "" ? "" : " " + l.value));
		}
		if (neko != null && js != null)
			throw new Failure(lines[0].file + ": -neko and -js in one build: use one target");
		return {neko: neko, js: js, cmds: neko == null && js == null ? [] : cmds, build: build.join("\n") + "\n"};
	}

	/** A command line as a program and its arguments: split at spaces, `"` keeps spaces together. **/
	public static function splitCommand(command:String):Array<String> {
		var parts = [];
		var cur = new StringBuf();
		var started = false, quoted = false;
		for (i in 0...command.length) {
			var c = command.charAt(i);
			if (c == '"') {
				quoted = !quoted;
				started = true;
			} else if (!quoted && (c == " " || c == "\t")) {
				if (started)
					parts.push(cur.toString());
				cur = new StringBuf();
				started = false;
			} else {
				cur.add(c);
				started = true;
			}
		}
		if (started)
			parts.push(cur.toString());
		return parts;
	}
}
=======
package hxmutate.runner;

import hxmutate.Failure;
import sys.io.File;

using StringTools;

/** One line of an hxml: an option and what follows it. **/
typedef HxmlLine = {
	file:String,
	number:Int,
	option:String,
	value:String
}

/** What the hxml says about running the tests (hxmutate.md, "Targets"). **/
typedef Analysis = {
	/** `neko` or `cpp` when the build is kept between runs; else null. **/
	kind:Null<String>,
	/** What it writes: the file `-neko` names, or the folder `-cpp` names; else null. **/
	out:Null<String>,
	/** The main class's name without its package (`-main a.b.Main` gives `Main`), when the hxml has one. **/
	main:Null<String>,
	/** Whether the hxml builds with `-debug` (hxcpp then names the program with `-debug` at the end). **/
	debug:Bool,
	/** The `--cmd` lines, in order, as written. **/
	cmds:Array<String>,
	/** The hxml without its `--cmd` lines: what builds the Neko program once. **/
	build:String
}

/** Reads an hxml: what the target is, which commands run the tests. **/
class Hxml {
	static final otherTargets = ["-hl", "--hl", "-js", "--js", "-java", "--java", "-jvm", "--jvm", "-cs", "--cs", "-php", "--php", "-python", "--python", "-lua", "--lua", "-swf", "--swf", "-as3", "--as3", "-cppia", "--cppia"];

	/** The lines of `text`; blank lines and `#` comments are left out. **/
	public static function parse(text:String, file:String):Array<HxmlLine> {
		var lines = [];
		var n = 0;
		for (raw in text.split("\n")) {
			n++;
			var l = raw.trim();
			if (l == "" || l.startsWith("#"))
				continue;
			var at = l.indexOf(" ");
			var tab = l.indexOf("\t");
			if (at < 0 || (tab >= 0 && tab < at))
				at = tab;
			lines.push({
				file: file,
				number: n,
				option: at < 0 ? l : l.substr(0, at),
				value: at < 0 ? "" : l.substr(at + 1).trim()
			});
		}
		return lines;
	}

	/** Reads the hxml at `path` (as written, so it names itself in errors) with the hxml files it includes put in place. **/
	public static function read(path:String, ?from:String, ?seen:Array<String>):Array<HxmlLine> {
		var full = from == null ? path : from + "/" + path;
		if (seen == null)
			seen = [];
		if (seen.indexOf(full) >= 0)
			throw new Failure('$path includes itself');
		seen.push(full);
		var text = try File.getContent(full) catch (e:Dynamic) throw new Failure('can\'t read $path: $e');
		var lines = [];
		for (l in parse(text, path)) {
			if (l.option.endsWith(".hxml") && !l.option.startsWith("-") && l.value == "")
				lines = lines.concat(read(l.option, from, seen));
			else
				lines.push(l);
		}
		seen.pop();
		return lines;
	}

	/** Decides how the tests are built and run, or says why they can't be. **/
	public static function analyse(lines:Array<HxmlLine>):Analysis {
		var kind:Null<String> = null;
		var out:Null<String> = null;
		var main:Null<String> = null;
		var debug = false;
		var cmds = [];
		var build = [];
		for (l in lines) {
			var where = l.file + ":" + l.number + ": ";
			switch l.option {
				case "--next", "--each":
					throw new Failure(where + l.option + " puts the tests in another section than the mutants: use one section");
				case "--connect":
					throw new Failure(where + "--connect: a compilation server keeps typed code from an earlier build, without the mutants");
				case "-cmd", "--cmd":
					cmds.push(l.value);
					continue;
				case "-neko", "--neko":
					kind = "neko";
					out = l.value;
				case "-cpp", "--cpp":
					kind = "cpp";
					out = l.value;
				case "-main", "--main", "-m":
					main = l.value.substr(l.value.lastIndexOf(".") + 1);
				case "-debug", "--debug":
					debug = true;
				case "-D" if (l.value == "debug"):
					debug = true;
				case o if (otherTargets.indexOf(o) >= 0):
					throw new Failure(where + o + ": only the Neko and hxcpp targets are supported (-neko FILE, -cpp DIR), besides --interp and --run");
				case _:
			}
			build.push(l.option + (l.value == "" ? "" : " " + l.value));
		}
		return {kind: kind, out: out, main: main, debug: debug, cmds: kind == null ? [] : cmds, build: build.join("\n") + "\n"};
	}

	/** A command line as a program and its arguments: split at spaces, `"` keeps spaces together. **/
	public static function splitCommand(command:String):Array<String> {
		var parts = [];
		var cur = new StringBuf();
		var started = false, quoted = false;
		for (i in 0...command.length) {
			var c = command.charAt(i);
			if (c == '"') {
				quoted = !quoted;
				started = true;
			} else if (!quoted && (c == " " || c == "\t")) {
				if (started)
					parts.push(cur.toString());
				cur = new StringBuf();
				started = false;
			} else {
				cur.add(c);
				started = true;
			}
		}
		if (started)
			parts.push(cur.toString());
		return parts;
	}
}
>>>>>>> theirs
