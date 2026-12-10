package hxmutate.rt;

/**
	A file that text is appended to, each write reaching the file at once, so a crash loses nothing
	already written. Bytes are written as they are (no `\n` turns into `\r\n`). On JS this is Node's `fs`
	(`Host` says why). Compiled into the user's tests: see `Host`.
**/
class Appender {
	#if js
	var fd:Int;
	#elseif sys
	var out:sys.io.FileOutput;
	#end

	public function new(path:String) {
		#if js
		fd = js.Syntax.code("require('fs').openSync({0}, 'a')", path);
		#elseif sys
		out = sys.io.File.append(path, true);
		#end
	}

	public function write(text:String):Void {
		#if js
		js.Syntax.code("require('fs').writeSync({0}, {1})", fd, text);
		#elseif sys
		out.writeString(text);
		out.flush();
		#end
	}

	public function close():Void {
		#if js
		js.Syntax.code("require('fs').closeSync({0})", fd);
		#elseif sys
		out.close();
		#end
	}
}
