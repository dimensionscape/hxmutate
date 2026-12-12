package hxmutate.rt;

/**
	What the runtime asks of the machine it runs on: an environment variable, a text file, the
	clock, the exit status. On Neko and the other `sys` targets these are `Sys` and files. On JS they
	are Node's `process` and `fs`, reached with `js.Syntax`, so the project's hxml needs no `hxnodejs`.

	In a browser there is no `process` and no file: the page asks hxmutate's own server, which serves it
	(`runner/BrowserRun.hx`), with synchronous requests made through `js.Syntax`. The mutant's id is in the
	page's address (`index.html?hxmutate=ID`); the other variables, the file of test patterns and the files
	that results are appended to are asked of the server, which answers only for the ones its run was given.
	A page opened without `hxmutate` in its address is not hxmutate's: nothing here is available.

	Compiled into the user's tests and run before their statics exist: nothing from the project's libraries.
**/
class Host {
	/** The variable `name`, or null when it is not set. **/
	public static function getEnv(name:String):Null<String> {
		#if js
		if (inBrowser()) {
			if (!asked())
				return null;
			if (name == Env.ACTIVE)
				return js.Syntax.code("(function(){var m=/[?&]hxmutate=([^&]*)/.exec(location.search);return m?decodeURIComponent(m[1]):''})()");
			return ask("GET", "/hxmutate/env?name=" + encode(name), null);
		}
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
		if (inBrowser()) {
			var text = ask("GET", "/hxmutate/read?path=" + encode(path), null);
			return text == null ? "" : text;
		}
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

	/** Ends the program with `code`. In a browser, tells hxmutate's server the run has ended with it. **/
	public static function exit(code:Int):Void {
		#if js
		if (inBrowser()) {
			end(code);
			return;
		}
		js.Syntax.code("process.exit({0})", code);
		#elseif sys
		Sys.exit(code);
		#end
	}

	/**
		Makes the exit status 1, unless the program exits with its own: a test failed. On JS, whoever
		runs the tests (utest's report, as a rule) may not end the program with a status, and Node
		then exits 0. The `sys` targets end with `exit`, so this does nothing there. In a browser it
		is remembered for `finish`.
	**/
	public static function failed():Void {
		#if js
		js.Syntax.code("if (typeof process !== 'undefined') process.exitCode = 1; if (typeof window !== 'undefined') window.hxmutateFailed = true");
		#end
	}

	/**
		The tests have all run. A page has no exit status, so in a browser this tells the server, with 1 when
		a test failed (`failed`) and 0 when none did. Elsewhere the program ends by itself, and this does nothing.
	**/
	public static function finish():Void {
		#if js
		if (inBrowser() && asked())
			end(js.Syntax.code("window.hxmutateFailed ? 1 : 0"));
		#end
	}

	/** Whether the runtime can reach the environment and files here. **/
	public static function available():Bool {
		#if js
		return !inBrowser() || asked();
		#elseif sys
		return true;
		#else
		return false;
		#end
	}

	#if js
	/** Whether this is a page in a browser: there is a document, and no Node. **/
	public static function inBrowser():Bool {
		return js.Syntax.code("typeof document !== 'undefined' && typeof location !== 'undefined' && typeof XMLHttpRequest !== 'undefined' && !(typeof process !== 'undefined' && process.versions && process.versions.node)");
	}

	/** Whether the page's address says hxmutate opened it: `?hxmutate=` in it. **/
	static function asked():Bool {
		return js.Syntax.code("/[?&]hxmutate=/.test(location.search)");
	}

	public static function encode(text:String):String {
		return js.Syntax.code("encodeURIComponent({0})", text);
	}

	/** A request to the page's server, waited for. The answer's text when it is 200; null for any other answer or none. **/
	public static function ask(method:String, path:String, body:Null<String>):Null<String> {
		return js.Syntax.code("(function(m,u,b){try{var x=new XMLHttpRequest();x.open(m,u,false);x.send(b);return x.status===200?x.responseText:null}catch(e){return null}})({0},{1},{2})", method, path, body);
	}

	static function end(code:Int):Void {
		ask("POST", "/hxmutate/end?code=" + code, "");
	}
	#end
}
