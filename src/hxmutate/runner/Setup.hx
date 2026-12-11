package hxmutate.runner;

import hxmutate.Failure;

using StringTools;

/**
	A project's own setup (`projects.md`): a command run before the build, and environment variables for
	the build and the tests. The functions take the folder and the fields, not the whole configuration,
	so that each build of `builds` can use them with its own.
**/
class Setup {
	/**
		Runs `command` (the program first) once in `dir`, with `env` set. A status other than 0 is a
		Failure that shows its output. Does nothing when `command` is null.
	**/
	public static function prepare(dir:String, command:Null<Array<String>>, ?env:Map<String, String>):Void {
		if (command == null)
			return;
		var r = Exec.run(command[0], command.slice(1), null, dir, env);
		if (r.code != 0)
			throw new Failure('prepare (${command.join(" ")}) exited with status ${r.code}:\n' + tail(r.stdout + "\n" + r.stderr));
	}

	/**
		The environment of a run: `fields` (the `env` of the configuration) with `run` (the run's own
		variables, such as a mutant's id) over them. Handed to `Exec.run`, which sets them for that
		process only, while the start lock is held. Null when there is none.
	**/
	public static function environment(fields:Null<Map<String, String>>, ?run:Map<String, String>):Null<Map<String, String>> {
		var empty = fields == null || !fields.keys().hasNext();
		if (empty)
			return run;
		var all = new Map<String, String>();
		for (k => v in fields)
			all.set(k, v);
		if (run != null)
			for (k => v in run)
				all.set(k, v);
		return all;
	}

	static function tail(text:String, lines = 30):String {
		var all = text.trim().split("\n");
		return all.slice(Std.int(Math.max(0, all.length - lines))).join("\n");
	}
}
