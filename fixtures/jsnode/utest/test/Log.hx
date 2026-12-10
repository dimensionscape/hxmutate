/** With `HXMUTATE_FIXTURE_LOG` set, adds a line: the mutant that is on and what ran. Node only, no library. **/
class Log {
	public static function add(what:String):Void {
		var env:Dynamic = js.Syntax.code("process.env");
		var path:String = env.HXMUTATE_FIXTURE_LOG;
		if (path != null && path != "")
			js.Syntax.code("require('fs').appendFileSync({0}, {1})", path, env.HXMUTATE_ACTIVE + "\t" + what + "\n");
	}
}
