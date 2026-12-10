package hxmutate.rt;

/**
	What the runtime asks of the machine it runs on: an environment variable, a text file, the
	clock, the exit status. On Neko and the other `sys` targets these are `Sys` and files. On JS they
	are Node's `process` and `fs`, reached with `js.Syntax`, so the project's hxml needs no `hxnodejs`.
	Where there is no `process` (a browser) the environment is empty and files can't be read.

	Compiled into the user's tests and run before their statics exist: nothing from the project's libraries.
**/
class Host {
	/** The variable `name`, or null when it is not set. **/
	public static function getEnv(name:String):Null<String> {
		#if js
		var v:Null<String> = js.Syntax.code("(typeof process !== 'undefined' && process.env) ? process.env[{0}] : undefined", name);
		return v == null ? null : v;
		#elseif sys
		return Sys.getEnv(name);
		#else
		return null;
		#end
	}

	/** The text of the file at `path`. **/
	public static function readText(path:String):String {
		#if js
		return js.Syntax.code("require('fs').readFileSync({0}, 'utf8')", path);
		#elseif sys
		return sys.io.File.getContent(path);
		#else
		return "";
		#end
	}

	/** Seconds, from any fixed moment. **/
	public static function time():Float {
		#if js
		return js.Syntax.code("Date.now()") / 1000;
		#elseif sys
		return Sys.time();
		#else
		return 0;
		#end
	}

	/** Ends the program with `code`. **/
	public static function exit(code:Int):Void {
		#if js
		js.Syntax.code("process.exit({0})", code);
		#elseif sys
		Sys.exit(code);
		#end
	}

	/**
		Makes the exit status 1, unless the program exits with its own: a test failed. On JS, whoever
		runs the tests (utest's report, as a rule) may not end the program with a status, and Node
		then exits 0. The `sys` targets end with `exit`, so this does nothing there.
	**/
	public static function failed():Void {
		#if js
		js.Syntax.code("if (typeof process !== 'undefined') process.exitCode = 1");
		#end
	}

	/** Whether the runtime can reach the environment and files here. **/
	public static inline function available():Bool {
		#if (js || sys)
		return true;
		#else
		return false;
		#end
	}
}
