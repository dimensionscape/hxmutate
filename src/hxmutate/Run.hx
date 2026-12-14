package hxmutate;

import hxmutate.runner.Cli;
import hxmutate.runner.Merge;
import hxmutate.runner.Runner;
import hxmutate.runner.Watchdog;

/**
	`haxelib run hxmutate`: haxelib runs run.n from the library's folder and passes the folder
	it was called from as the last argument, with HAXELIB_RUN=1.
**/
class Run {
	static function main() {
		var args = Sys.args().copy();
		// Internal: the process that stops the test runs when hxmutate is stopped (see `Watchdog`).
		if (args[0] == "--hxmutate-watch") {
			Watchdog.main(args.slice(1));
			Sys.exit(0);
		}
		Watchdog.enable(Sys.programPath());
		// Answered before any option is parsed: `--version` prints the name and the version, and exits 0.
		if (args.indexOf("--version") >= 0) {
			Sys.println('hxmutate ${Version.VERSION}');
			Sys.exit(0);
		}
		// `--help` and `-h` print each option and exit 0.
		if (args.indexOf("--help") >= 0 || args.indexOf("-h") >= 0) {
			Sys.println(Cli.help());
			Sys.exit(0);
		}
		var libDir = Sys.getCwd();
		var projectDir = Sys.getCwd();
		if (Sys.getEnv("HAXELIB_RUN") == "1" && args.length > 0)
			projectDir = args.pop();
		// `merge FILE... --out DIR` reads report files and runs no tests (see `Merge`).
		if (args.length > 0 && args[0] == "merge")
			Sys.exit(Merge.run(projectDir, args.slice(1)));
		Sys.exit(Runner.run(projectDir, libDir, null, null, Cli.parse(args)));
	}
}
