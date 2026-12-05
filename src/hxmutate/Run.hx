package hxmutate;

import hxmutate.runner.Cli;
import hxmutate.runner.Runner;

/**
	`haxelib run hxmutate`: haxelib runs run.n from the library's folder and passes the folder
	it was called from as the last argument, with HAXELIB_RUN=1.
**/
class Run {
	static function main() {
		var args = Sys.args().copy();
		// Answered before any option is parsed: `--version` prints the name and the version, and exits 0.
		if (args.indexOf("--version") >= 0) {
			Sys.println('hxmutate ${Version.VERSION}');
			Sys.exit(0);
		}
		var libDir = Sys.getCwd();
		var projectDir = Sys.getCwd();
		if (Sys.getEnv("HAXELIB_RUN") == "1" && args.length > 0)
			projectDir = args.pop();
		Sys.exit(Runner.run(projectDir, libDir, null, null, Cli.parse(args)));
	}
}
