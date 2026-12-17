package hxmutate.runner;

import hxmutate.Paths;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** One error of the C++ compiler, as it printed it. **/
typedef CppError = {
	/** The file, relative to the build folder (`src/pkg/X.cpp`, `include/pkg/X.h`), or null when it is not one hxcpp generated. **/
	file:Null<String>,
	/** The line in that file. **/
	line:Int,
	/** The message, starting at `error`: `error C2676: ...` (MSVC) or `error: ...` (gcc, clang). **/
	message:String
}

/** Where a generated C++ file came from. **/
typedef CppSource = {
	/** The Haxe type, `pack.Name`, as hxcpp names it in the generated code. **/
	type:String,
	/** The Haxe file as the generated code names it: relative to a class path (`pkg/X.hx`). **/
	file:String,
	/** The Haxe line the C++ line belongs to; 0 when it can't be told. **/
	line:Int
}

/**
	Reads the C++ compiler's errors in a build's output, and says which Haxe file a generated C++
	file is made from. hxcpp compiles the C++ it generates in the build folder (`src/pkg/X.cpp`,
	`include/pkg/X.h`), and prints the compiler's own messages: MSVC's `FILE(LINE): error C1234: ...`
	or gcc's and clang's `FILE:LINE:COL: error: ...`. hxcpp prints a failed compile's output after
	`Error: `, so the first line can start with it: clang's first line is its first error. A generated
	file names its Haxe file in its stack frames, and marks the Haxe lines in `HXLINE(n)`.
**/
class CppErrors {
	static var msvc = ~/^(?:Error:\s+)?(.+?)\((\d+)(?:,\d+)?\)\s*:\s*((?:fatal )?error\s+C\d+\s*:.*)$/;
	static var gcc = ~/^(?:Error:\s+)?(.+?):(\d+):(?:\d+:)?\s*((?:fatal )?error:.*)$/;
	static var frame = ~/STACK_FRAME\((?:_hx_pos_\w+,)?\s*"([^"]*)"/;
	static var source = ~/"([^"\n]*\.hx)"/;
	static var haxeLine = ~/^\s*HX(?:LINE|DLIN)\(\s*(\d+)\)/;

	/** Every C++ error in the output, in the order the compiler printed them. **/
	public static function parse(output:String, buildDir:String):Array<CppError> {
		var errors:Array<CppError> = [];
		for (raw in CompilerErrors.plain(output).split("\n")) {
			var t = raw.trim();
			if (msvc.match(t))
				errors.push({file: generated(msvc.matched(1), buildDir), line: Std.parseInt(msvc.matched(2)), message: msvc.matched(3).trim()});
			else if (gcc.match(t))
				errors.push({file: generated(gcc.matched(1), buildDir), line: Std.parseInt(gcc.matched(2)), message: gcc.matched(3).trim()});
		}
		return errors;
	}

	/** The lines of the output that are C++ errors, as printed: what to show of a build that fails. **/
	public static function lines(output:String):Array<String> {
		var found = [];
		for (raw in CompilerErrors.plain(output).split("\n")) {
			var t = raw.trim();
			if (msvc.match(t) || gcc.match(t))
				found.push(t);
		}
		return found;
	}

	/** `file` as the compiler printed it, relative to the build folder when it is a file hxcpp generated there; else null. **/
	static function generated(file:String, buildDir:String):Null<String> {
		var f = Paths.normalize(file);
		if (f.startsWith("./"))
			f = f.substr(2);
		if (f.length > 1 && f.charAt(1) == ":" || f.startsWith("/"))
			f = Paths.relative(buildDir, f);
		if (f == null || !(f.startsWith("src/") || f.startsWith("include/")))
			return null;
		return f;
	}

	/**
		The Haxe code that line `line` of the generated file `file` (as `parse` gives it) comes from, or
		null when the generated code isn't there or names no Haxe file. A header says nothing of its own:
		the class's `.cpp` does, and the line is then 0.
	**/
	public static function origin(buildDir:String, file:String, line:Int):Null<CppSource> {
		var isHeader = file.startsWith("include/");
		var stem = file.substr(file.indexOf("/") + 1);
		stem = stem.substr(0, stem.lastIndexOf("."));
		var cpp = buildDir + "/src/" + stem + ".cpp";
		if (!FileSystem.exists(cpp))
			return null;
		var lines = File.getContent(cpp).replace("\r", "").split("\n");
		var type:Null<String> = null;
		var haxe:Null<String> = null;
		for (l in lines) {
			if (l.indexOf("STACK_FRAME(") < 0 || !frame.match(l) || !source.match(l))
				continue;
			type = frame.matched(1);
			haxe = source.matched(1);
			break;
		}
		if (haxe == null)
			return null;
		var at = 0;
		if (!isHeader) {
			// A mutant's own code has a made-up position, which the generated code marks as line 1: look past it, but not out of the function.
			var i = Std.int(Math.min(line, lines.length)) - 1;
			while (i >= 0) {
				if (haxeLine.match(lines[i])) {
					var n = Std.parseInt(haxeLine.matched(1));
					if (at == 0)
						at = n;
					if (n != 1) {
						at = n;
						break;
					}
				} else if (lines[i].indexOf("HX_STACKFRAME(") >= 0)
					break;
				i--;
			}
		}
		return {type: type, file: haxe, line: at};
	}

	/**
		The Haxe type a generated class is, as the mutants' functions name it (`pack.Name.function`): an
		abstract's code is in a class `_Mod.Name_Impl_` and a private class's in `_Mod.Name`.
	**/
	public static function haxeType(generated:String):String {
		var parts = generated.split(".");
		var last = parts[parts.length - 1];
		if (last.endsWith("_Impl_")) {
			parts[parts.length - 1] = last.substr(0, last.length - 6);
			if (parts.length > 1 && parts[parts.length - 2].startsWith("_"))
				parts.splice(parts.length - 2, 1);
		}
		return parts.join(".");
	}
}
