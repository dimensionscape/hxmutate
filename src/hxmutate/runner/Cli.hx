package hxmutate.runner;

import hxmutate.runner.Shard.Part;

using StringTools;

/**
	The options of `haxelib run hxmutate`:

	- `--mutate PATTERN`, any number of times: for this run, these patterns replace `mutate` of the
	  configuration (`null` when there is none);
	- `--tests PATTERN`, any number of times: for this run, these patterns replace `tests` of the
	  configuration (`null` when there is none);
	- `--list`: print the mutants and stop, with no test run (see `Runner.run`);
	- `--only ID`, any number of times: test only these mutants and print their statuses (see `Only`);
	- `--concurrency N`: for this run, test N mutants at once in place of `concurrency` of the configuration;
	- `--fresh`: start over, whatever a stopped run saved (see `Saved`);
	- `--incremental`: keep every result when the run finishes, and reuse those of an earlier run that still hold (see `Incremental`);
	- `--force`: with `--incremental`, run every mutant again and save fresh results;
	- `--config FILE`: read the configuration from FILE in place of `hxmutate.json`; it keeps its own saved results;
	- `--shard K/N`: run the Kth of N parts of the mutants and write `mutation-KofN.json` (see `Shard`).

	`error` says what is wrong with the command line (an option hxmutate doesn't know, a missing
	pattern, a stray word); `Runner.run` stops with it as its message and exit status 2.
**/
typedef Options = {
	?mutate:Array<String>,
	?list:Bool,
	?only:Array<String>,
	?tests:Array<String>,
	?concurrency:Int,
	?fresh:Bool,
	?incremental:Bool,
	?force:Bool,
	?shard:Part,
	?config:String,
	?error:String
}

class Cli {
	/** What `--help` and `-h` print: each option with one line about it. **/
	public static function help():String {
		return [
			"usage: haxelib run hxmutate [options]",
			"",
			"Mutation testing for Haxe: runs from the folder that holds hxmutate.json.",
			"",
			"options:",
			"  --mutate PATTERN      mutate the files this glob matches, in place of `mutate` (repeat for more)",
			"  --tests PATTERN       run only the tests this pattern picks, in place of `tests` (repeat for more)",
			"  --list                print the mutants and stop, with no test run",
			"  --only ID             test only this mutant and print its status (repeat for more)",
			"  --concurrency N       test N mutants at once, in place of `concurrency`",
			"  --config FILE         read the configuration from FILE, in place of hxmutate.json",
			"  --fresh               start over, whatever a stopped run saved",
			"  --incremental         keep every result, and reuse those of the last run that still hold",
			"  --force               with --incremental, run every mutant again and save fresh results",
			"  --shard K/N           run the Kth of N parts of the mutants, and write mutation-KofN.json",
			"  --version             print the version",
			"  --help, -h            print this help",
			"",
			"merge reports:",
			"  haxelib run hxmutate merge FILE... --out DIR",
			"                        merge report files, such as the parts of --shard, into DIR/mutation.json and DIR/mutation.html"
		].join("\n");
	}

	/** `args` is what the command line holds after the project folder haxelib appends. **/
	public static function parse(args:Array<String>):Options {
		var o:Options = {list: false};
		var i = 0;
		while (i < args.length) {
			var a = args[i];
			if (a == "--list") {
				o.list = true;
			} else if (a == "--mutate") {
				var pattern = i + 1 < args.length ? args[i + 1] : "";
				if (pattern == "" || pattern.startsWith("--")) {
					o.error = "--mutate needs a pattern, such as src/**/*.hx";
					return o;
				}
				if (o.mutate == null)
					o.mutate = [];
				o.mutate.push(pattern);
				i++;
			} else if (a == "--tests") {
				var pattern = i + 1 < args.length ? args[i + 1] : "";
				if (pattern == "" || pattern.startsWith("--")) {
					o.error = "--tests needs a pattern, such as math.*";
					return o;
				}
				if (o.tests == null)
					o.tests = [];
				o.tests.push(pattern);
				i++;
			} else if (a == "--only") {
				var id = i + 1 < args.length ? args[i + 1] : "";
				if (id == "" || id.startsWith("--")) {
					o.error = "--only needs a mutant id, such as 6f1d09c2a4be";
					return o;
				}
				if (o.only == null)
					o.only = [];
				o.only.push(id);
				i++;
			} else if (a == "--config") {
				var file = i + 1 < args.length ? args[i + 1] : "";
				if (file == "" || file.startsWith("--")) {
					o.error = "--config needs a file, such as other.json";
					return o;
				}
				o.config = file;
				i++;
			} else if (a == "--fresh") {
				o.fresh = true;
			} else if (a == "--incremental") {
				o.incremental = true;
			} else if (a == "--force") {
				o.force = true;
			} else if (a == "--shard") {
				var part = i + 1 < args.length ? Shard.parse(args[i + 1]) : null;
				if (part == null) {
					o.error = "--shard needs a part such as 2/8: K of N parts, K from 1 to N";
					return o;
				}
				o.shard = part;
				i++;
			} else if (a == "--concurrency") {
				var n = i + 1 < args.length ? Std.parseInt(args[i + 1]) : null;
				if (n == null || n < 1 || "" + n != args[i + 1]) {
					o.error = "--concurrency needs a number of workers, 1 or more, such as 4";
					return o;
				}
				o.concurrency = n;
				i++;
			} else {
				o.error = a.startsWith("-") ? 'unknown option $a' : 'unexpected argument $a';
				return o;
			}
			i++;
		}
		return o;
	}
}
