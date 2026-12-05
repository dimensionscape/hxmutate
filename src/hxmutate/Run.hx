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
		var libDir = Sys.getCwd();
		var projectDir = Sys.getCwd();
		if (Sys.getEnv("HAXELIB_RUN") == "1" && args.length > 0)
			projectDir = args.pop();
		Sys.exit(Runner.run(projectDir, libDir, null, null, Cli.parse(args)));
	}
}
