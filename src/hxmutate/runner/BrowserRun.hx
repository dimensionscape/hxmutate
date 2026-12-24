package hxmutate.runner;

import haxe.Timer;
import haxe.io.Bytes;
import hxmutate.Failure;
import hxmutate.rt.Env;
import hxmutate.runner.Exec.ExecResult;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import sys.net.Socket;
import sys.thread.Lock;
import sys.thread.Mutex;
import sys.thread.Thread;

using StringTools;

/** A page a test run opens in a browser (`targets.md`, "JS in a browser"). **/
typedef Page = {
	/** The folder the page's server serves: the build's output, absolute. **/
	folder:String,
	/** The page opened in it, with `?hxmutate=ID` after it. **/
	file:String,
	/** The browser's program. **/
	browser:String,
	/** The folder the profile folders of the runs go in: each run has one of its own. **/
	profiles:String
}

/**
	One test run in a browser. The run serves the build's folder on a free port of 127.0.0.1 of its own, starts the
	browser headless on a profile folder of its own with `index.html?hxmutate=ID`, and ends when the page says the
	tests have ended (`/hxmutate/end?code=N`), when it reports an uncaught error (`/hxmutate/error`), when the
	browser itself ends, or at the time limit. Then the browser and everything it started is stopped, as a test
	program's process tree is (`Tree`), and its profile folder is taken away.

	The result has the shape of `Exec.run`'s, so that a run in a browser is a test run like any other: 0 is
	every test passed, 1 a test failed or the page had an error, `timedOut` the time limit, the run's or a test's.

	Besides the files of the build, the server answers (`rt/Host.hx` asks):
	- `GET /hxmutate/env?name=NAME`: the variable the run was given, for the names the runtime reads;
	- `GET /hxmutate/read?path=PATH`: the file of test patterns (`HXMUTATE_TESTS`), and no other;
	- `POST /hxmutate/append?path=PATH`: appends the body to the results file or the coverage file the run was given, and no other;
	- `POST /hxmutate/end?code=N`, `/hxmutate/error`, `/hxmutate/log`: how the run ended, an uncaught error, a console message.
	The server is the run's own: it is closed when the run ends, and nothing it was sent after the end counts.
**/
class BrowserRun {
	/**
		A variable (of the environment, or of `env` in `hxmutate.json`) with more flags for the browser, separated by spaces:
		`--no-sandbox` where the browser can't make its sandbox, in a container or on a CI machine.
	**/
	public static inline var FLAGS = "HXMUTATE_BROWSER_FLAGS";

	/** The folders profiles are made in, for `sweep`. **/
	static final roots:Array<String> = [];

	/** Held to make a run's profile folder and to list `roots`. **/
	static final folders = new Mutex();

	/**
		Held while a browser is started and while a file is appended to. On Windows a process takes every open
		file with it, so a browser started while another run's server has the results file open would keep it
		open until it ended, and the file could not be deleted for the next run.
	**/
	public static final starting = new Mutex();

	/** The environment variables the page may ask for. **/
	public static final asked = [Env.COVERAGE, Env.TESTS, Env.RESULTS, Env.WORKER];

	/** What the page's server puts in a page that has a `<head>`: uncaught errors and console messages go to the server. **/
	public static final injected = "<script>(function(){var n=0;"
		+ "function post(p,t){try{var x=new XMLHttpRequest();x.open('POST',p,false);x.send(t);}catch(e){}}"
		+ "function text(a){return Array.prototype.map.call(a,function(v){try{return typeof v==='string'?v:(v&&v.stack)||JSON.stringify(v)}catch(e){return String(v)}}).join(' ')}"
		+ "['log','info','warn','error'].forEach(function(k){var o=console[k];console[k]=function(){if(n++<2000){try{var x=new XMLHttpRequest();x.open('POST','/hxmutate/log',true);x.send(k+': '+text(arguments));}catch(e){}}return o.apply(console,arguments)}});"
		+ "window.addEventListener('error',function(e){post('/hxmutate/error',(e.message||'error')+' at '+(e.filename||'')+':'+(e.lineno||0)+':'+(e.colno||0)+(e.error&&e.error.stack?'\\n'+e.error.stack:''))});"
		+ "window.addEventListener('unhandledrejection',function(e){var r=e.reason;post('/hxmutate/error','unhandled rejection: '+((r&&r.stack)||r))});"
		+ "})()</script>";

	/**
		One test run of `page`, taking at most `timeout` seconds (none when null). `env` holds the run's variables over the
		process's own (`Plan.runTests`). With `clock` the run is also stopped when one of its tests runs longer than its own limit.
	**/
	public static function run(page:Page, ?timeout:Float, ?env:Map<String, String>, ?clock:TestClock):ExecResult {
		if (clock != null)
			clock.begin(starting);
		var start = Timer.stamp();
		var visit = new Visit(page, name -> {
			var v = env != null && env.exists(name) ? env.get(name) : Sys.getEnv(name);
			return v == null || v == "" ? null : v;
		});
		var id = visit.lookup(Env.ACTIVE);

		var server = new Socket();
		var port = 0;
		try {
			server.bind(new sys.net.Host("127.0.0.1"), 0);
			server.listen(32);
			port = server.host().port;
		} catch (e:Dynamic) {
			throw new Failure('can\'t open a port on 127.0.0.1 for the browser: $e');
		}
		var profile = profileFolder(page.profiles, port);
		var url = 'http://127.0.0.1:$port/${page.file}?hxmutate=' + (id == null ? "" : id.urlEncode());
		var extra = visit.lookup(FLAGS);
		var how = Tree.wrap(Exec.command(page.browser, flags(profile, url, extra == null ? [] : [for (f in extra.split(" ")) if (f != "") f])));
		var p:Process;
		starting.acquire();
		try {
			p = new Process(how.command.program, how.command.args);
		} catch (e:Dynamic) {
			starting.release();
			server.close();
			throw new Failure('can\'t start the browser ${page.browser}: $e');
		}
		starting.release();
		var pid = p.getPid();
		Watchdog.add(pid, how.mode);
		var out = "", err = "";
		var done = new Lock();
		Thread.create(() -> {
			try out = p.stdout.readAll().toString() catch (_:Dynamic) {}
			done.release();
		});
		Thread.create(() -> {
			try err = p.stderr.readAll().toString() catch (_:Dynamic) {}
			done.release();
		});
		var exited = new Lock();
		var gone = false;
		var browserCode:Null<Int> = null;
		Thread.create(() -> {
			try browserCode = p.exitCode() catch (_:Dynamic) {}
			gone = true;
			exited.release();
		});

		var timedOut = false;
		var browserEnded = false;
		while (!visit.over()) {
			if ((timeout != null && Timer.stamp() - start >= timeout) || (clock != null && clock.late(starting))) {
				timedOut = true;
				break;
			}
			if (gone) {
				browserEnded = true;
				// What it sent just before it ended may still be on its way in.
				Sys.sleep(0.2);
				break;
			}
			try {
				if (Socket.select([server], null, null, 0.1).read.length > 0) {
					var client = server.accept();
					Thread.create(() -> visit.serve(client));
				}
			} catch (_:Dynamic) {}
		}
		var code = visit.close();
		Tree.kill(pid, how.mode);
		try p.kill() catch (_:Dynamic) {}
		if (!gone)
			exited.wait(10);
		Watchdog.remove(pid);
		try server.close() catch (_:Dynamic) {}
		done.wait(2);
		done.wait(2);
		try p.close() catch (_:Dynamic) {}
		removeFolder(profile);

		var log = visit.text();
		var result:ExecResult = {code: 0, timedOut: false, stdout: log, stderr: "", seconds: Timer.stamp() - start};
		if (timedOut) {
			result.code = null;
			result.timedOut = true;
		} else if (visit.failure != null) {
			result.code = 1;
			result.stdout = log + "page error: " + visit.failure + "\n";
		} else if (code != null) {
			result.code = code;
		} else {
			// The browser ended with nothing said about the tests.
			result.code = 1;
			result.stderr = 'the browser ended (${browserEnded && browserCode != null ? "status " + browserCode : "stopped"}) before the page said the tests had ended\n' + err.trim() + "\n" + out.trim();
		}
		if (result.code != 0 && !timedOut) {
			var failed = failedTests(visit.lookup(Env.RESULTS));
			if (failed != "")
				result.stdout += failed;
		}
		result.seconds = Timer.stamp() - start;
		return result;
	}

	/** The tests the results file says failed, one per line; nothing when there is no file. **/
	static function failedTests(results:Null<String>):String {
		if (results == null || !FileSystem.exists(results))
			return "";
		var lines = [];
		for (l in File.getContent(results).replace("\r", "").split("\n")) {
			var f = l.split("\t");
			if (f.length > 2 && f[0] == "test" && f[2] == "fail")
				lines.push("failed: " + f[1] + "\n");
		}
		return lines.join("");
	}

	/** The browser's command line for `url`: headless, a fresh profile, nothing that asks or updates. **/
	static function flags(profile:String, url:String, extra:Array<String>):Array<String> {
		var folder = Sys.systemName() == "Windows" ? profile.replace("/", "\\") : profile;
		return [
			"--headless=new",
			"--user-data-dir=" + folder,
			"--no-first-run",
			"--no-default-browser-check",
			"--disable-extensions",
			"--disable-sync",
			"--disable-component-update",
			"--disable-background-networking",
			"--disable-default-apps",
			"--disable-popup-blocking",
			"--disable-renderer-backgrounding",
			"--disable-background-timer-throttling",
			"--enable-unsafe-swiftshader",
			"--autoplay-policy=no-user-gesture-required",
			"--mute-audio",
			"--window-size=1024,768"
		].concat(extra).concat([url]);
	}

	/** A new profile folder under `root` for the run on `port`. **/
	static function profileFolder(root:String, port:Int):String {
		folders.acquire();
		try {
			if (roots.indexOf(root) < 0)
				roots.push(root);
			makeDirs(root);
		} catch (_:Dynamic) {}
		folders.release();
		var path = root + "/run-" + port;
		removeFolder(path);
		makeDirs(path);
		return path;
	}

	static function makeDirs(path:String):Void {
		if (path == "" || FileSystem.exists(path))
			return;
		var parent = path.lastIndexOf("/");
		if (parent > 0)
			makeDirs(path.substr(0, parent));
		try FileSystem.createDirectory(path) catch (_:Dynamic) {}
	}

	/** Takes a folder away; the browser may hold a file a moment after it was stopped, so it is tried again. **/
	public static function removeFolder(path:String):Void {
		for (i in 0...10) {
			if (!FileSystem.exists(path))
				return;
			try {
				deleteAll(path);
			} catch (_:Dynamic) {}
			if (!FileSystem.exists(path))
				return;
			Sys.sleep(0.2);
		}
	}

	static function deleteAll(path:String):Void {
		// A link to nothing (Chrome leaves SingletonLock and others in its profile, on Linux) can't be asked: it is deleted as a file.
		var folder = try FileSystem.isDirectory(path) catch (_:Dynamic) false;
		if (!folder) {
			FileSystem.deleteFile(path);
			return;
		}
		for (f in FileSystem.readDirectory(path))
			try deleteAll(path + "/" + f) catch (_:Dynamic) {}
		FileSystem.deleteDirectory(path);
	}

	/**
		Stops every browser process still running on a profile folder under the folders runs used, and takes those
		folders away: what is left when a stopped process lost its children. Called when a run ends; does nothing
		when no run used a browser.
	**/
	public static function sweep():Void {
		var found = roots.copy();
		roots.resize(0);
		if (found.length == 0)
			return;
		for (pid in left(found))
			Tree.kill(pid, Sys.systemName() == "Windows" ? "tree" : "walk");
		for (r in found)
			removeFolder(r);
	}

	/** The processes running with a profile folder under one of `roots`: browsers a run did not stop. **/
	public static function left(roots:Array<String>):Array<Int> {
		var windows = Sys.systemName() == "Windows";
		var wanted = [for (r in roots) (windows ? r.replace("/", "\\") : r).toLowerCase()];
		var lines = windows ? output("powershell", [
			"-NoProfile",
			"-NonInteractive",
			"-Command",
			"Get-CimInstance Win32_Process | Where-Object { $_.CommandLine } | ForEach-Object { '' + $_.ProcessId + ' ' + $_.CommandLine }"
		]) : output("ps", ["-A", "-o", "pid=,args="]);
		var pids = [];
		for (line in lines.split("\n")) {
			line = line.trim();
			var space = line.indexOf(" ");
			var pid = space < 0 ? null : Std.parseInt(line.substr(0, space));
			if (pid == null)
				continue;
			var command = line.substr(space + 1).toLowerCase();
			for (w in wanted)
				if (command.indexOf("--user-data-dir=" + w) >= 0 || command.indexOf("--user-data-dir=\"" + w) >= 0)
					pids.push(pid);
		}
		return pids;
	}

	static function output(program:String, args:Array<String>):String {
		try {
			var p = new Process(program, args);
			var text = p.stdout.readAll().toString();
			p.stderr.readAll();
			p.exitCode();
			p.close();
			return text;
		} catch (_:Dynamic) {
			return "";
		}
	}
}

/** What one run's server knows: how the page said the run ended, and what it logged. **/
private class Visit {
	public var failure:Null<String> = null;
	public var lookup:String->Null<String>;

	var page:Page;
	var lock = new Mutex();
	var code:Null<Int> = null;
	var closed = false;
	var log:Array<String> = [];

	public function new(page:Page, lookup:String->Null<String>) {
		this.page = page;
		this.lookup = lookup;
	}

	/** Whether the page has said how the run ended. **/
	public function over():Bool {
		lock.acquire();
		var r = code != null || failure != null;
		lock.release();
		return r;
	}

	/** Nothing more is taken from the page; the code it ended with, if it did. **/
	public function close():Null<Int> {
		lock.acquire();
		closed = true;
		var r = code;
		lock.release();
		return r;
	}

	public function text():String {
		lock.acquire();
		var r = log.length == 0 ? "" : log.join("\n") + "\n";
		lock.release();
		return r;
	}

	/** The last 200 lines the page logged are kept: what a failed run shows is the end of it. **/
	function note(text:String):Void {
		for (line in text.rtrim().split("\n"))
			log.push(line.rtrim());
		while (log.length > 200)
			log.shift();
	}

	/** Answers one request on `client`, and closes it. **/
	public function serve(client:Socket):Void {
		try {
			client.setTimeout(60);
			var request = client.input.readLine().split(" ");
			var length = 0;
			while (true) {
				var header = client.input.readLine().trim();
				if (header == "")
					break;
				var colon = header.indexOf(":");
				if (colon > 0 && header.substr(0, colon).toLowerCase() == "content-length")
					length = Std.parseInt(header.substr(colon + 1).trim());
			}
			var body = length > 0 ? client.input.read(length).toString() : "";
			var target = request[1] == null ? "/" : request[1];
			var query = new Map<String, String>();
			var question = target.indexOf("?");
			if (question >= 0) {
				for (pair in target.substr(question + 1).split("&")) {
					var eq = pair.indexOf("=");
					if (eq > 0)
						query.set(pair.substr(0, eq), pair.substr(eq + 1).urlDecode());
				}
				target = target.substr(0, question);
			}
			if (target.startsWith("/hxmutate/"))
				command(client, request[0], target.substr(10), query, body);
			else
				file(client, request[0], target.urlDecode());
		} catch (_:Dynamic) {}
		try client.close() catch (_:Dynamic) {}
	}

	function command(client:Socket, method:String, name:String, query:Map<String, String>, body:String):Void {
		switch name {
			case "env":
				var n = query.get("name");
				var v = n == null || BrowserRun.asked.indexOf(n) < 0 ? null : lookup(n);
				v == null ? send(client, 404, "text/plain", "") : send(client, 200, "text/plain; charset=utf-8", v);
			case "read":
				var wanted = lookup(Env.TESTS);
				var path = query.get("path");
				if (wanted != null && path != null && same(wanted, path) && FileSystem.exists(wanted))
					send(client, 200, "text/plain; charset=utf-8", File.getContent(wanted));
				else
					send(client, 404, "text/plain", "");
			case "append":
				var path = query.get("path");
				var allowed = path != null && (same(path, lookup(Env.RESULTS)) || same(path, lookup(Env.COVERAGE)));
				lock.acquire();
				var accepted = allowed && !closed && code == null && failure == null;
				if (accepted) {
					BrowserRun.starting.acquire();
					try {
						var f = File.append(path, true);
						f.writeString(body);
						f.close();
					} catch (_:Dynamic) {
						accepted = false;
					}
					BrowserRun.starting.release();
				}
				lock.release();
				send(client, accepted ? 200 : 403, "text/plain", "");
			case "end":
				lock.acquire();
				if (!closed && code == null) {
					var n = Std.parseInt(query.get("code"));
					code = n == null ? 1 : n;
				}
				lock.release();
				send(client, 200, "text/plain", "");
			case "error":
				lock.acquire();
				if (!closed && failure == null && code == null)
					failure = body.trim();
				lock.release();
				send(client, 200, "text/plain", "");
			case "log":
				lock.acquire();
				if (!closed)
					note(body);
				lock.release();
				send(client, 200, "text/plain", "");
			default:
				send(client, 404, "text/plain", "");
		}
	}

	static function same(a:Null<String>, b:Null<String>):Bool {
		return a != null && b != null && a.replace("\\", "/") == b.replace("\\", "/");
	}

	/** A file of the build's folder. A page that has a `<head>` gets the script that reports errors. **/
	function file(client:Socket, method:String, target:String):Void {
		var relative = target.startsWith("/") ? target.substr(1) : target;
		if (relative == "")
			relative = page.file;
		if (relative.split("/").indexOf("..") >= 0 || relative.indexOf("\\") >= 0 || relative.indexOf(":") >= 0) {
			send(client, 403, "text/plain", "");
			return;
		}
		var path = page.folder + "/" + relative;
		if (!FileSystem.exists(path) || FileSystem.isDirectory(path)) {
			// Like any server, a body with the status: a page's own tests may read it.
			send(client, 404, "text/plain", "404 Not Found");
			return;
		}
		var bytes = File.getBytes(path);
		var type = mime(relative);
		if (type.startsWith("text/html")) {
			var html = bytes.toString();
			var head = ~/<head[^>]*>/i;
			html = head.match(html) ? head.replace(html, head.matched(0) + BrowserRun.injected) : BrowserRun.injected + html;
			bytes = Bytes.ofString(html);
		}
		sendBytes(client, 200, type, bytes, method == "HEAD");
	}

	static function mime(name:String):String {
		var dot = name.lastIndexOf(".");
		return switch (dot < 0 ? "" : name.substr(dot + 1).toLowerCase()) {
			case "html", "htm": "text/html; charset=utf-8";
			case "js", "mjs": "text/javascript; charset=utf-8";
			case "json", "map": "application/json";
			case "css": "text/css; charset=utf-8";
			case "svg": "image/svg+xml";
			case "xml": "application/xml";
			case "txt": "text/plain; charset=utf-8";
			case "png": "image/png";
			case "jpg", "jpeg": "image/jpeg";
			case "gif": "image/gif";
			case "ico": "image/x-icon";
			case "wasm": "application/wasm";
			case "woff": "font/woff";
			case "woff2": "font/woff2";
			case "ttf": "font/ttf";
			case "eot": "application/vnd.ms-fontobject";
			case "ogg", "oga": "audio/ogg";
			case "mp3": "audio/mpeg";
			case "wav": "audio/wav";
			case "m4a": "audio/mp4";
			case "flac": "audio/flac";
			case "mp4": "video/mp4";
			case "webm": "video/webm";
			default: "application/octet-stream";
		}
	}

	static function send(client:Socket, status:Int, type:String, text:String):Void {
		sendBytes(client, status, type, Bytes.ofString(text), false);
	}

	static function sendBytes(client:Socket, status:Int, type:String, bytes:Bytes, headOnly:Bool):Void {
		var reason = switch status {
			case 200: "OK";
			case 403: "Forbidden";
			case 404: "Not Found";
			default: "Error";
		}
		client.output.writeString('HTTP/1.1 $status $reason\r\nContent-Type: $type\r\nContent-Length: ${bytes.length}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n');
		if (!headOnly)
			client.output.write(bytes);
		client.output.flush();
	}
}
