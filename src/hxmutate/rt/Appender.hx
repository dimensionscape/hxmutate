package hxmutate.rt;

/**
	A file that text is appended to, each write reaching the file at once, so a crash loses nothing
	already written. Bytes are written as they are (no `\n` turns into `\r\n`). On JS this is Node's `fs`
	(`Host` says why); in a browser each write is a request to hxmutate's server, which appends it to the
	file (the two it was given). Compiled into the user's tests: see `Host`.
**/
class Appender {
	#if js
	var fd:Int;
	var path:String;
	#elseif sys
	var out:sys.io.FileOutput;
	#end

	public function new(path:String) {
		#if js
		if (Host.inBrowser())
			this.path = path;
		else
			fd = js.Syntax.code("require('fs').openSync({0}, 'a')", path);
		#elseif sys
		out = sys.io.File.append(path, true);
		#end
	}

	public function write(text:String):Void {
		#if js
		if (path != null)
			Host.ask("POST", "/hxmutate/append?path=" + Host.encode(path), text);
		else
			js.Syntax.code("require('fs').writeSync({0}, {1})", fd, text);
		#elseif sys
		out.writeString(text);
		out.flush();
		#end
	}

	public function close():Void {
		#if js
		if (path == null)
			js.Syntax.code("require('fs').closeSync({0})", fd);
		#elseif sys
		out.close();
		#end
	}
}
