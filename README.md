# hxmutate

Mutation testing for Haxe.

hxmutate makes small changes to your code, like turning `>=` into `>`, and runs your tests against each one. If the tests still pass, they aren't really checking that line. Those changes are called mutants, and the ones your tests miss are the interesting part.

It was loosely inspired by [Stryker](https://stryker-mutator.io).

```
$ haxelib run hxmutate
hxmutate: building the tests
hxmutate: running the tests without mutants
hxmutate: 5 mutants to run
[1/5] Survived EqualityOperator src/Calc.hx:3 age > 18
[2/5] Killed EqualityOperator src/Calc.hx:3 age < 18
[3/5] Survived EqualityOperator src/Calc.hx:7 age > 18
[4/5] Killed EqualityOperator src/Calc.hx:7 age < 18
[5/5] Survived LogicalOperator src/Calc.hx:7 age >= 18 || citizen
hxmutate: 5 mutants, 2 killed, 0 timeout, 3 survived, 0 no coverage, 0 compile errors
mutation score: 40.0% (40.0% of covered)
report: reports/mutation.html
```

A bigger run also prints `hxmutate: about 4 min left, not counting timeouts` once it has run twice as many mutants as it has workers, from the pace so far.

## Install

```
haxelib install hxmutate
```

You need Haxe 4.3 and Neko on your `PATH`, and tests that exit with a non-zero status when they fail (utest does). The tests can run on `--interp`, Neko, hxcpp, JS on Node or JS in a browser. See Targets.

Tested with Haxe 4.3.7, Neko 2.4.1 and utest 1.13.2, on Windows and Linux. For hxcpp, CI builds with libhxcpp 6.0.4 (the maintained hxcpp: `haxelib install libhxcpp`, then `haxelib run libhxcpp setup`), MSVC on Windows and g++ on Linux. For JS, it runs the tests on Node, or in headless Chrome or Edge (tried with Chrome on Windows).

## Getting started

Say you have this class:

```haxe
class Calc {
	public static function isAdult(age:Int):Bool {
		return age >= 18;
	}

	public static function canVote(age:Int, citizen:Bool):Bool {
		return age >= 18 && citizen;
	}
}
```

and a test for it:

```haxe
class TestMain extends utest.Test {
	function testAdult() {
		utest.Assert.isTrue(Calc.isAdult(30));
		utest.Assert.isFalse(Calc.isAdult(5));
	}

	function testVote() {
		utest.Assert.isTrue(Calc.canVote(30, true));
	}

	static function main() {
		utest.UTest.run([new TestMain()]);
	}
}
```

run by a `test.hxml`:

```
-cp src
-cp test
-lib utest
-main TestMain
--interp
```

Put an `hxmutate.json` next to `test.hxml`:

```json
{ "hxml": "test.hxml" }
```

Then run `haxelib run hxmutate` from that folder. You get the output at the top of this page, an HTML report in `reports/mutation.html`, and `reports/survivors.txt`.

Three mutants survived. Open `survivors.txt`:

```
src/Calc.hx
  Calc.isAdult
    Survived   b35f972822f6 3:10 EqualityOperator age >= 18 -> age > 18   tests: TestMain
  Calc.canVote
    Survived   712378c3d178 7:10 EqualityOperator age >= 18 -> age > 18   tests: TestMain
    Survived   bbd7b4bcda2b 7:10 LogicalOperator age >= 18 && citizen -> age >= 18 || citizen   tests: TestMain
3 mutants to look at in 1 file
```

In the first line, `b35f972822f6` is the mutant's id, and `3:10` is where it sits. hxmutate changed `age >= 18` to `age > 18` and every test still passed, because nothing tests an 18-year-old. `tests:` names the test classes that run this code, so a new test goes there. Add these checks to the tests in `TestMain`:

```haxe
utest.Assert.isTrue(Calc.isAdult(18));
utest.Assert.isFalse(Calc.isAdult(17));
utest.Assert.isFalse(Calc.canVote(30, false));
utest.Assert.isTrue(Calc.canVote(18, true));
```

Check just that mutant:

```
$ haxelib run hxmutate --only b35f972822f6
[1/1] Killed EqualityOperator src/Calc.hx:3 age > 18
```

hxmutate switches a mutant on by setting the environment variable `HXMUTATE_ACTIVE` to its id for that run. Unset, empty or naming no mutant, the build behaves exactly as your source does.

A line ends with `(only when !flash)` when that code is compiled only under a `#if`, after a file's name, a function's or a mutant's; a line shows only what the line above it doesn't. Build the new test under the same condition. A `--shard` part's `survivors-KofN.txt` and the `survivors.txt` of `merge` show the same.

The `&&` to `||` mutant survived because nothing tested a non-citizen, which `canVote(30, false)` now does. Run everything again and all five are killed.

Some survivors can't be killed. In a loop that counts up by one, `i < n` and `i != n` act the same. Put the mutant in `ignore` with a reason and it stops coming back:

```json
{ "hxml": "test.hxml", "ignore": [{ "id": "6f1d09c2a4be", "reason": "i != n is the same as i < n here" }] }
```

To see the mutants without running anything, use `haxelib run hxmutate --list`. On a big project, work through one file at a time with `--mutate src/Calc.hx`.

A `mutate` pattern that starts with `!` leaves out the files it matches, whatever the order: `["src/**/*.hx", "!src/Macro.hx"]`. `--mutate` works the same way. A pattern that matches no file is named in a warning, and the run goes on.

A file that `mutate` matches but the tests don't compile has no mutants. The summary says how many there are, names up to ten, and counts the rest: `hxmutate: 21 files match mutate but are not in the test build`, then the files, then `and 11 more`.

Add `reports/` and `.hxmutate/` to your `.gitignore` (with `--config`, `.hxmutate-*/` too).

## Tests in their own folder

If your `test.hxml` only works from inside `test/` (it says `-cp ../src`, say), use `dir`:

```json
{ "dir": "test", "hxml": "test.hxml" }
```

The build and the tests run in `test/`. Paths in `mutate` and in the report stay relative to the project root, so the default `src/**/*.hx` still finds your code.

## Several test programs

If your tests are built as several programs over one source tree, list them in `builds`, in place of `hxml` and `lime`. Each build has a `name` and its own `dir`, `hxml` or `lime`, and `run`; every other setting is shared.

```json
{
  "mutate": ["src/lime/**/*.hx"],
  "builds": [
    {"name": "tools", "dir": "tests/tools", "hxml": "test.hxml"},
    {"name": "unit", "dir": "tests/unit", "lime": {"target": "neko", "args": ["-release"]}}
  ]
}
```

Each build is built once, and kept on its own: after an edit to one build's tests, only that build is built again. A mutant runs against the tests of every build that reaches it. The report has one line for it, and its status is the first that any build gives it: `Killed`, `Timeout`, `Survived`, `NoCoverage`, `Ignored`, `CompileError`.

With several builds, a test's name starts with its build's name and a colon, such as `unit:math.Vector2Test.testAdd`, in the report and in `tests` patterns. A pattern with no build name applies to every build: `"tests": ["tools:*", "unit:math.*"]` keeps `unit` to its `math` tests and leaves `tools` whole. A pattern with a build name leaves the other builds' tests whole too, so `"tests": ["unit:math.*"]` alone still runs every test of `tools`.

## Setup before the build

`prepare` is a command that runs once, in `dir`, before the build, for a test build that a script writes or for files the tests need. If it exits with a status other than 0, the run stops and shows its output. With `builds`, each build can have its own `prepare`; a build with none runs the top-level one.

```json
{"dir": "tests/geom", "prepare": ["haxe", "--run", "MakeHxml"], "hxml": "test.hxml"}
```

`env` sets environment variables for the build and for every test run, on top of the environment hxmutate started in. For example, this lets a Lime test program run with no window, so 16 workers don't open 16 windows:

```json
{"dir": "tests/unit", "lime": {"target": "linux"}, "env": {"SDL_VIDEODRIVER": "dummy"}}
```

If the baseline passes but the test framework reported no test, hxmutate warns before testing any mutant and carries on:

```
hxmutate: warning: the tests passed with no mutant active, but no test ran: check that the test program starts its tests
```

## Targets

hxmutate reads the target from your hxml. With `-neko`, `-cpp` or `-js`, Haxe compiles once with every mutant in the build, and each mutant is one run of the program. That's much faster than `--interp`, which compiles again for every mutant.

hxmutate keeps the build and uses it again when nothing it was made from has changed: the files the compiler read, the hxml, the libraries, the settings that change the build, hxmutate, Haxe, and the program it wrote. It prints `hxmutate: using the last build: nothing it was made from has changed`, so `--list` or a run that stopped at the baseline doesn't make you wait for the build again. `--fresh` builds again. A Lime build is kept too (see Lime).

Don't build or run the tests yourself in the same folder while hxmutate runs: both write the program your hxml names. hxmutate notices and stops with an error, and the next run carries on.

| The hxml has | Each test run |
| --- | --- |
| `--interp` or `--run` | `haxe`, which compiles again each time |
| `-neko FILE` | the hxml's `--cmd` lines, or `neko FILE` |
| `-cpp DIR` | the hxml's `--cmd` lines, or the program hxcpp built in `DIR` |
| `-js FILE` | the hxml's `--cmd` lines, or `node FILE`; with `page`, the page in a browser |

Lime's `html5` target, and a `-js` hxml with `page`, run in a browser (see JS in a browser). Use one target per hxml. `-js` with another target is an error. So are `-hl`, `-java`, `-python` and the other targets.

### hxcpp

Say `-cpp` in your `test.hxml`:

```
-cp src
-cp test
-lib utest
-main TestMain
-cpp bin/cpp
```

You need hxcpp (hxmutate is tested with libhxcpp, see Install) and a C++ compiler hxcpp can find: MSVC on Windows, g++ on Linux. On Windows, start from a Visual Studio developer prompt, so hxcpp finds `cl.exe`.

hxmutate runs `haxe` once, then the C++ compiler. Each test run starts `bin/cpp/TestMain.exe` (`bin/cpp/TestMain` outside Windows), or the hxml's `--cmd` lines if it has any. With `-debug` the program is `TestMain-debug`. With no `-main` and no `--cmd`, hxmutate can't tell what to run, and stops.

On the `Calc` example above, one Windows machine took about 23 seconds for the first run, most of it the C++ compiler, and about 5 for the second.

`bin/cpp` stays after the run, because it holds the compiled objects (see below). Add it to your `.gitignore`.

#### C++ that doesn't compile

Haxe can accept a mutant that the C++ compiler rejects. When that happens, every mutant of that Haxe file is `CompileError`, with the compiler's first message for the file as the reason, and the build is tried again without them. The mutants of the other files run. Say a mutant in `src/Buffer.hx` makes MSVC fail with `error C2676`: all of `src/Buffer.hx`'s mutants are `CompileError`, with that message, and nothing else is affected.

If the C++ fails with no mutant in it, the error is in your project, and hxmutate stops and shows the compiler's errors.

#### Building again

A second run compiles only the C++ that changed. A mutant's number is made from the mutant itself, not from how many came before it, so editing one function changes the code of its own file and nothing else. The compiled objects are in the `-cpp` folder. For Lime, they are in `.hxmutate/build/<target>/obj`, which stays when the run ends. Delete the folder to build everything again.

### JS on Node

Say `-js` in your `test.hxml`:

```
-cp src
-cp test
-lib utest
-main TestMain
-js bin/test.js
```

hxmutate runs `haxe` once, then `node bin/test.js` for the baseline and for each mutant. If the hxml has `--cmd node bin/test.js`, that runs instead. Your hxml needs no extra library: hxmutate's code reads the environment and writes its files on Node by itself. On the `Calc` example above you get the same five mutants and the same ids as with Neko.

`node` must be on your `PATH`. Without it, hxmutate stops with `test.hxml builds JS (bin/test.js) and the tests run on Node, and node is not on the PATH`. This holds even when your `--cmd` lines start something else.

### JS in a browser

Code that only runs in a browser, such as Lime's HTML5 back end, is tested in a headless browser. Two ways ask for it: a Lime project with `lime.target` `html5` (see Lime below), and a `-js` hxml with `page` in `hxmutate.json`. Without `page`, a `-js` hxml runs on Node.

For a plain `-js` build, `page` names the HTML page to open, relative to `dir`. The page loads your compiled file, and the file has to be in the page's folder, since that folder is all hxmutate serves:

```json
{"hxml": "test.hxml", "page": "bin/index.html"}
```

with `-js bin/test.js` in `test.hxml` and `<script src="test.js"></script>` in `bin/index.html`. hxmutate builds once, as it does for Node, then serves `bin/` and opens the page for each run. With `builds`, `page` goes in each build, next to `hxml`. `page` is an error with `lime` or `run`, with an hxml that has no `-js` line or has `--cmd` lines, and when the `-js` file is outside the page's folder. The page itself is yours: Haxe doesn't write one.

For Lime, hxmutate runs `lime build html5` once and serves its output folder; for `page`, it serves the page's folder. Either way it serves on a free port of `127.0.0.1`, and for the baseline and each mutant starts Chrome or Edge headless on a profile folder of its own, opening the page (`index.html`, or your `page`) with `?hxmutate=ID` added to its address. The id of the mutant is read from the address. A page has no exit status and no files, so the test framework's adapter sends hxmutate each test's result, the coverage and the end of the run, with requests to that server. This needs **utest**: a browser build with no test framework hxmutate knows is an error.

- A run fails when a test fails, or when the page has an uncaught error or an unhandled promise rejection (hxmutate puts a small script at the top of the page it serves to hear of them).
- A run that hasn't said it ended by its time limit is `Timeout`, and its browser is stopped with everything it started. No browser is left running when a run ends, and each run's profile folder is taken away.
- The browser is Chrome, else Edge, whichever is found in its usual place or on the `PATH`. `browser` in `hxmutate.json` names another program, or a path.
- `HXMUTATE_BROWSER_FLAGS`, in the environment or in `env` in `hxmutate.json`, adds flags to the browser's command line, separated by spaces. On a CI machine or in a container where Chrome can't make its sandbox, set it to `--no-sandbox`.
- Each run starts a browser, so a run takes a second or more longer than the same tests on Node; with many workers there are as many browsers.

## Lime

If you build with Lime, use `lime` in place of `hxml` (see Configuration). hxmutate runs `lime build` once, into `.hxmutate/build/`, so your own build is untouched, and starts each test run there.

That build stays when the run ends, and the next run uses it again when nothing it was made from has changed. To find out, hxmutate runs `lime update` in a folder of its own, which takes a second or two, and looks at what comes out: the project file, the assets, the templates, the libraries and their native parts all count. In a Git checkout Lime compiles the number of commits into the program, so a commit builds again. A project file with `<prebuild>`, `<postbuild>` or `<module>`, or with a `${...}` in the path of an `<include>`, `<icon>`, `<dependency>` or `<template>`, is built on every run, since hxmutate can't tell what those read.

`lime.target` can be `neko`, `html5`, or `windows`, `linux` or `mac`, which Lime builds with hxcpp. A native target only works on the machine of that name: `windows` on Windows, and so on. Asked for another machine's target, or any other target (`hl`, `android`), hxmutate says so and exits with 2.

With `html5`, the tests run in a browser (see JS in a browser above). For example, the HTML5 back end of Lime, which a Neko build never compiles:

```json
{"dir": "tests/unit", "lime": {"target": "html5", "args": ["-release"]}, "mutate": ["src/lime/_internal/backend/html5/**/*.hx"]}
```

With `builds`, the same tests on two targets are one report: a mutant in code only one target compiles (`#if js`) has that build's status.

```json
{"mutate": ["src/lime/**/*.hx"], "builds": [
  {"name": "unit-neko", "dir": "tests/unit", "lime": {"target": "neko", "args": ["-release"]}},
  {"name": "unit-html5", "dir": "tests/unit", "lime": {"target": "html5", "args": ["-release"]}}
]}
```

On Windows and macOS, every test run of a Lime build opens a window, several at a time. Before the baseline hxmutate says so, once, and how to run without one: `env` with `SDL_VIDEODRIVER` set to `dummy` (see Configuration). It says nothing on Linux, for `html5`, when `env` sets `SDL_VIDEODRIVER`, or when `run` is given.

Windows is tested. On Linux, CI tries a native Lime run, which needs a virtual display, and it isn't a required check yet. Mac has not been tried at all.

For example, Lime's math tests as a Windows program:

```json
{"dir": "tests/unit", "lime": {"target": "windows", "args": ["-release"]}, "mutate": ["src/lime/math/**/*.hx"], "tests": ["math.*"]}
```

C++ the compiler rejects is handled as for hxcpp above, and the second run builds only what changed.

### The tools tests

Lime's `tests/tools` suite is a plain Neko build of about 2,000 tests, run from the root of a full checkout. Install `format`, `hxp` and `utest` as its README says, then put this in the root of your Lime checkout:

```json
{"dir": "tests/tools", "hxml": "test.hxml", "mutate": ["src/lime/tools/ConfigData.hx"]}
```

A bigger file like `ConfigData.hx` takes about ten minutes on 16 workers. For a quicker first run, try a smaller one:

```
$ haxelib run hxmutate --mutate src/lime/tools/Asset.hx
hxmutate: 33 mutants to run
...
hxmutate: 37 mutants, 25 killed, 0 timeout, 8 survived, 4 no coverage, 0 compile errors
mutation score: 67.6% (75.8% of covered)
```

That took a little over five minutes on 16 workers.

Lime's `.gitignore` doesn't cover `.hxmutate/`, `reports/` or `tests/tools/bin/`, so add them to `.git/info/exclude`.

### The unit tests

To test Lime's math classes, put this in the root of the checkout:

```json
{"dir": "tests/unit", "lime": {"target": "neko", "args": ["-release"]}, "mutate": ["src/lime/math/**/*.hx"], "tests": ["math.*"]}
```

```
$ haxelib run hxmutate
hxmutate: 731 mutants to run
...
hxmutate: 763 mutants, 556 killed, 0 timeout, 175 survived, 32 no coverage, 0 compile errors
mutation score: 72.9% (76.1% of covered)
```

That took about a minute on 16 workers.

## OpenFL

OpenFL's tests are one program for each folder under `tests/`, built by a script. One hxml does for all of them. With `lime` and `utest` installed, save this in a checkout as `tests/neko.hxml`:

```
-main Tests
-cp src
-cp ../../src
-lib utest
-lib lime
-D openfl
-D openfl-unit-testing
-neko bin/neko/Test.n
```

and this in its root as `hxmutate.json`:

```json
{
  "mutate": ["src/openfl/geom/Point.hx"],
  "builds": [
    {"name": "displayobject", "dir": "tests/displayobject", "hxml": "../neko.hxml"},
    {"name": "errors", "dir": "tests/errors", "hxml": "../neko.hxml"},
    {"name": "eventdispatcher", "dir": "tests/eventdispatcher", "hxml": "../neko.hxml"},
    {"name": "externalinterface", "dir": "tests/externalinterface", "hxml": "../neko.hxml"},
    {"name": "filters", "dir": "tests/filters", "hxml": "../neko.hxml"},
    {"name": "geom", "dir": "tests/geom", "hxml": "../neko.hxml"},
    {"name": "globalization", "dir": "tests/globalization", "hxml": "../neko.hxml"},
    {"name": "graphics", "dir": "tests/graphics", "hxml": "../neko.hxml"},
    {"name": "input", "dir": "tests/input", "hxml": "../neko.hxml"},
    {"name": "loader", "dir": "tests/loader", "hxml": "../neko.hxml"},
    {"name": "movieclip", "dir": "tests/movieclip", "hxml": "../neko.hxml"},
    {"name": "renderer-dom", "dir": "tests/renderer-dom", "hxml": "../neko.hxml"},
    {"name": "security", "dir": "tests/security", "hxml": "../neko.hxml"},
    {"name": "sensors", "dir": "tests/sensors", "hxml": "../neko.hxml"},
    {"name": "shader", "dir": "tests/shader", "hxml": "../neko.hxml"},
    {"name": "sharedobject", "dir": "tests/sharedobject", "hxml": "../neko.hxml"},
    {"name": "socket", "dir": "tests/socket", "hxml": "../neko.hxml"},
    {"name": "sound", "dir": "tests/sound", "hxml": "../neko.hxml"},
    {"name": "stage", "dir": "tests/stage", "hxml": "../neko.hxml"},
    {"name": "stage3d", "dir": "tests/stage3d", "hxml": "../neko.hxml"},
    {"name": "system", "dir": "tests/system", "hxml": "../neko.hxml"},
    {"name": "textfield", "dir": "tests/textfield", "hxml": "../neko.hxml"},
    {"name": "tilemap", "dir": "tests/tilemap", "hxml": "../neko.hxml"},
    {"name": "urlloader", "dir": "tests/urlloader", "hxml": "../neko.hxml"},
    {"name": "urlrequest", "dir": "tests/urlrequest", "hxml": "../neko.hxml"},
    {"name": "utils", "dir": "tests/utils", "hxml": "../neko.hxml"}
  ]
}
```

```
$ haxelib run hxmutate
hxmutate: 19 mutants to run, up to 20 runs
...
hxmutate: 40 mutants, 16 killed, 0 timeout, 3 survived, 21 no coverage, 0 compile errors
mutation score: 40.0% (84.2% of covered)
```

That took about four and a half minutes on 16 workers, nearly all of it the 26 builds. The next run uses them again. To go faster, keep only the builds whose tests matter to the files you mutate.

These are the folders whose tests run on Neko without a window. `application`, `bitmapdata`, `filesystem` and `nativewindow` build too, but run no test there.

OpenFL's `.gitignore` doesn't cover `.hxmutate/` or `reports/`, so add them to `.git/info/exclude`.

## Configuration

Only `hxml`, `lime` or `builds` is required.

| Field | Default | |
| --- | --- | --- |
| `hxml` | | The hxml that builds and runs your tests, relative to `dir` |
| `lime` | | Build with Lime instead: `target` (`neko`, `html5`, or `windows`, `linux`, `mac`), `args` for `lime build`, and `project` |
| `page` | none | With a `-js` hxml: the page to open in a browser, relative to `dir`, in the folder of the `-js` file. Without it the build runs on Node |
| `browser` | Chrome, else Edge | The browser program for a build that runs in one (`page` or `html5`): a name on the `PATH` or a path |
| `builds` | | Several test builds in one run, in place of `hxml` and `lime`: each has a `name`, `dir`, `hxml` (with `page`) or `lime`, `run` and `prepare` |
| `dir` | `.` | Folder the build and tests run in |
| `prepare` | none | Command that runs once in `dir` before the build, as a list: `["haxe", "--run", "MakeHxml"]` |
| `env` | none | Environment variables for the build and every test run, as an object of strings |
| `concurrency` | half your logical processors | How many mutants are tested at once |
| `mutator.excludedMutations` | none | Mutators to turn off, by name |
| `mutator.includedMutations` | none | Mutators that are off unless asked for, to turn on |
| `run` | from the hxml | Command for one test run, as a list: `["neko", "bin/test.n"]` |
| `mutate` | `["src/**/*.hx"]` | Files to mutate, as glob patterns |
| `timeoutMS` | `5000` | Added to the time limit for each test run |
| `timeoutFactor` | `1.5` | Multiplies the baseline time in the time limit |
| `dryRunTimeoutMinutes` | `5` | Longest the first, unmutated test run may take. With utest, the error also names the last test that started |
| `thresholds.break` | none | Fail with exit code 1 below this score (0 to 100) |
| `reportDir` | `reports` | Where the reports go |
| `coverageAnalysis` | `perTest` | `off`, `all` or `perTest`: how much the first run records |
| `testSelection` | `class` | `class` or `method`: run whole test classes, or only the methods that reach a mutant |
| `tests` | all | Test name patterns, `*` for anything and `!` to leave out: `["math.*", "!math.Matrix4Test.*"]`. With only `!` patterns, every other test runs |
| `ignoreStatic` | `false` | Skip mutants reached only outside tests, like static initialisers |
| `ignore` | none | Mutants to skip, each with an `id` and a `reason` |
| `incremental` | `false` | The same as `--incremental`, on every run |

With utest, hxmutate finds which tests reach each mutant with no setup, and runs a mutant against only those, stopping at the first failure. A mutant no test reaches isn't run.

Unknown fields and wrong types are errors, so typos don't get silently ignored.

hxmutate reads the hxml you point it at, as it is. You don't need a second copy or an extra library in it. Targets other than `--interp`, Neko, hxcpp and JS, and `--next`, `--each` and `--connect`, are rejected with the line they're on.

## Command line

| | |
| --- | --- |
| `--list` | Print every mutant with its id, and exit without running tests |
| `--mutate PATTERN` | Mutate these files instead of `mutate`, for this run. Can be repeated |
| `--only ID` | Run just this mutant, with no report. Can be repeated. With `builds`, every build that compiles it runs it and prints its status |
| `--tests PATTERN` | Run only matching tests, instead of `tests`. Can be repeated |
| `--concurrency N` | Test N mutants at once, instead of `concurrency` |
| `--config FILE` | Read the configuration from FILE instead of `hxmutate.json`. FILE and the paths in it are relative to the folder you run in. Each config file keeps its own saved results, in `.hxmutate-NAME/` |
| `--fresh` | Ignore the results a stopped run saved, and start over |
| `--incremental` | Keep every result, and reuse those of the last run that still hold |
| `--force` | With `--incremental`, run every mutant again and save fresh results |
| `--shard K/N` | Run the Kth of N parts of the mutants, and write `reports/mutation-KofN.json` |
| `--version` | Print the version |
| `--help`, `-h` | Print each option with a line about it |

## Several at once

hxmutate tests as many mutants at once as half your logical processors. Change that with `concurrency`, or `--concurrency 4` for one run. The report comes out the same.

Before the first mutant, the tests run once on every worker at once, and the slowest run sets the time limits. If a test fails only under that load, hxmutate says so and carries on:

```
hxmutate: 1 test is unreliable under load: system.TimerTest.testDelay
```

Unless `coverageAnalysis` is `perTest`, it can't tell which test it was, so it halves the workers and tries again:

```
hxmutate: the tests fail when 16 run at once: using 8 workers
```

That one round doesn't find every such test. So when it names one, each mutant that is killed is run again at once, against only the class of the test that failed. If a test fails again, the mutant is `Killed`. If none does, hxmutate names that test too:

```
hxmutate: 1 more test is unreliable under load: media.FadeTest.testFadeOut
```

A test that your program crashes in the middle of counts as a test that failed. When a run fails with no failing test, such as a program that exits with an error after its last test, the same tests run again.

Copies of a test that share a file or a port fail together, so that second run can fail for the same reason as the first. So once every mutant has run, each test class that killed one runs once more with no mutant, on every worker at once. A test that fails there is named in the same way, and the mutants it killed are run again alone.

When the round names no test, a kill counts after one run, as it does with one worker.

Any `Timeout`, any mutant killed by an unreliable test, and any other kill that didn't happen again is run again alone at the end, a few at a time (a quarter of the workers, at least one), and the new status replaces the old one. If that run fails, the mutant runs once more with nothing else running, and that run decides. Those last runs go one at a time, so they can add a lot to a run with many of them: tests that each use their own files and ports (see `HXMUTATE_WORKER` below) keep them few. A run stopped at its limit isn't run again while the others go on: the run alone has three times the limit, and that is the only second try:

```
hxmutate: alone: Survived (was Timeout) EqualityOperator src/Calc.hx:3 age > 18
```

With `perTest`, only the tests in doubt run again. A test that runs out of time, or that fails and is unreliable under load, is set aside, and the mutant's other tests go on at once. At the end only the tests set aside run again:

- If another test killed the mutant, one that failed isn't run again. One that ran out of time is, as it decides between `Killed` and `Timeout`.
- After three timeouts the mutant's run stops there. If the first of the three runs out of time again, the mutant is a `Timeout`. If not, the rest of its tests follow.
- A test that passes only after another test of its class runs with its whole class.
- When hxmutate can't tell which test it was, all the mutant's tests run again.

Each test run gets an environment variable, `HXMUTATE_WORKER`, set to its worker's number, from 1 up to `concurrency`. The first run, with no mutant, is worker 1, so a test that needs its own file or port can build the name from it.

If there were timeouts, the summary says how long they took, such as `(timeouts took 9 min 20 s)`. That is the sum over the workers, so it can be longer than the run.

A test run that times out is stopped along with everything it started. Ctrl-C does the same, and prints how far it got:

```
hxmutate: stopped: 1234 of 3219 mutants have results. Run again to continue, or with --fresh to start over.
```

Each result is saved in `.hxmutate/saved.jsonl` as its mutant finishes, so the next run in that project carries on from there:

```
hxmutate: continuing: 1234 of 3219 mutants already have results
```

That only works if nothing changed: hxmutate's version, `hxmutate.json`, `--mutate`, `--tests`, `--only`, and every file the tests compile. If something did, hxmutate says what, and starts over:

```
hxmutate: starting over: src/Calc.hx changed since the stopped run
```

`--fresh` starts over whatever is saved. A finished run removes the saved results. hxmutate leaves nothing in the system's temporary folder: the folder it makes for the process that stops test runs when hxmutate is stopped is gone when a run finishes, stops with an error, or is stopped with Ctrl-C. On Windows the exit status after Ctrl-C is the system's, not 130.

## In parts

`--shard K/N` runs one part of the mutants, so a big run can go over several machines: each takes the mutants whose id, read as a number, leaves the remainder K - 1 when divided by N. Every machine builds and runs the baseline, then writes `reports/mutation-KofN.json` and `reports/survivors-KofN.txt` (the survivors list of its own mutants) and no `mutation.html`, and `thresholds.break` isn't checked. The N parts together are every mutant, once.

```
haxelib run hxmutate --shard 2/8
```

Put the parts' reports in one folder and merge them:

```
haxelib run hxmutate merge reports/mutation-1of8.json reports/mutation-2of8.json ... --out reports
```

That writes `mutation.json`, `mutation.html` and `survivors.txt` in `--out` (the survivors list of the merged report, with the lines of a whole run's), prints the summary, and checks `thresholds.break` from `hxmutate.json` in the current folder, if there is one. A mutant in several files takes the first of `Killed`, `Timeout`, `Survived`, `NoCoverage`, `Ignored`, `CompileError` that any of them gives it, so a `Survived` from a Neko report and a `Killed` from an hxcpp report is `Killed`. Reports whose source differs for the same file name are an error that names the file.

## Incremental runs

With `--incremental` (or `"incremental": true`), a finished run keeps every mutant's result in `.hxmutate/incremental.json`, and the next run takes a result from there when nothing it rests on has changed:

```
hxmutate: 3219 mutants: 3190 results reused, 29 to run
```

A result rests on the mutant, the text of the function it is in, the tests that reach it and the file of each of those test classes, `hxmutate.json` (but not `concurrency` or `reportDir`) and hxmutate's version. Without per-test coverage, a change to any test file runs every mutant again.

It doesn't rest on other code the tests go through. If a function that a test calls changes, and neither the mutant's function nor the test's file does, the earlier result is kept. So take the score for a release from a run without `--incremental`. `--incremental --force` runs every mutant and saves fresh results. A run without `--incremental` leaves the saved results alone.

## Mutators

- EqualityOperator swaps `==` and `!=`, and turns `<` into `<=` and `>=` (and likewise for the others).
- LogicalOperator swaps `&&` and `||`.
- ConditionalExpression replaces the condition of an `if`, `?:`, `while` or `do while` with `true` and with `false`. Loops only get `false`.
- BooleanLiteral swaps `true` and `false`, and turns `!x` into `x`.
- UnaryOperator turns `-a` and `~a` into `a`.
- UpdateOperator swaps `++` and `--`, before or after.
- AssignmentOperator swaps `+=` and `-=`, `*=` and `/=`, `<<=` and `>>=`, `&=` and `|=`.
- BlockStatement empties the body of a `Void` function, and the block of an `if`, `else`, loop, `try` or `catch`.
- ArithmeticOperator swaps `+` and `-`, `*` and `/`.
- StringLiteral turns a string into `""`, and `""` into `"hxmutate"`. A string with interpolation (`'id-$n'`) becomes `""` too.

ArithmeticOperator is off unless you ask for it, because before types are known a `+` that joins two strings looks like one that adds numbers, and most of its mutants don't compile. Turn it on with:

```json
{ "hxml": "test.hxml", "mutator": { "includedMutations": ["ArithmeticOperator"], } }
```

StringLiteral is off unless you ask for it too: in Lime, it would change the name in each `CFFI.load` call that binds a native function, hundreds of mutants that every test kills at start-up. Add `"StringLiteral"` to `includedMutations` to turn it on. It leaves a `case` pattern, a default value, an `inline` variable, a metadata argument and the code string of `untyped __js__(...)`, `js.Syntax.code(...)` and the like as written.

BlockStatement leaves an empty block, a constructor, a block that sets a variable declared without a value, a block with a `return` in an `inline` function, and a block that ends in `return` with a value or in `throw` when that is how its function ends (emptying it would leave no return). AssignmentOperator doesn't swap `*=` and `/=` when the right side is `1` or `-1`, since both give the same value.

A mutant that doesn't compile (a `-` on two strings, say) is reported as `CompileError` and the rest still run. hxmutate leaves out as little as it can: the mutant's own place first, the whole function last. When it has to leave out a whole function or file, it then finds which of its mutants cause the error, and puts the others back. If a macro fails on a mutated file and the compiler doesn't name it, hxmutate finds that file and makes its mutants `CompileError`.

Macros, code inside `macro` blocks, and code your test build doesn't compile are left alone. So is code a macro wrote with a position of yours: a mutant is made only where the source text is the code it replaces. A mutant's text in the report is the branch that was compiled, with the `#if` and `#end` lines left out. An `inline` function or a generic class gets one set of mutants, however many times it's compiled.

To keep hxmutate away from something, mark it `@:noMutate`. That works on a class, a field or an expression. `@:noMutate("LogicalOperator")` turns off just that mutator there.

## Results

| Status | |
| --- | --- |
| `Killed` | The tests failed. Good |
| `Survived` | The tests passed. Worth a look |
| `Timeout` | The tests ran too long, twice. Counts as caught |
| `NoCoverage` | No test reaches it, so it wasn't run. Counts as missed |
| `Ignored` | It's in `ignore`, or `ignoreStatic` skipped it. Not counted |
| `CompileError` | The mutant didn't compile. Not counted |

The time limit is `baseline × timeoutFactor + timeoutMS`, where the baseline is how long your tests take with no mutant. With utest, each test has such a limit of its own as well, so a mutant that loops forever in a quick test is stopped within seconds, however long the other tests take. A mutant that hits the limit gets a second try at three times the limit, so a busy machine doesn't turn a survivor into a timeout. With more than one worker that second try is the check alone at the end (see Several at once), so a mutant that never ends is stopped twice, not four times.

The score is killed plus timeouts, out of everything except compile errors and ignored mutants. The score in brackets also leaves out `NoCoverage`, so it judges only the code your tests reach. Before any mutant runs, your tests must pass on their own; if they don't, hxmutate stops.

Exit codes: `0` when the run finished (and the score met `thresholds.break`, if set), `1` when the score is below it, `2` when hxmutate couldn't run at all. Finding nothing to mutate is also a `2`, so an empty run can't pass a CI gate.

## Reports

`reports/mutation.json` uses the [mutation-testing-report-schema](https://github.com/stryker-mutator/mutation-testing-elements/tree/master/packages/report-schema) format (version 2). `reports/mutation.html` shows it in a browser, straight from disk. The page loads its viewer script from unpkg, so it needs a network connection.

`reports/survivors.txt` lists the mutants the tests missed. In `mutation.json`, each mutant has `coveredBy`, the tests that reach it, and `killedBy`, the test that failed.

## Not there yet

- HashLink, and the other Haxe targets
- Lime targets other than `neko`, `html5`, `windows`, `linux` and `mac`
- Building from OpenFL `project.xml` files

## Building from source

```
haxe run.hxml          # builds run.n
haxe test.hxml         # runs hxmutate's own tests (needs utest)
haxe tools/pack.hxml   # builds the haxelib zip into dist/
```

[CHANGELOG.md](CHANGELOG.md) lists what changed in each version.

## License

MIT
