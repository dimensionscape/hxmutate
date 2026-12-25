# Changelog

## Unreleased

### Changed

- hxmutate keeps the test build and uses it again when nothing it was made from has changed, so `--list`, or a run that stops at the baseline, no longer makes the next run build again. It says `hxmutate: using the last build: nothing it was made from has changed`. `--fresh` builds again. This goes for Lime builds too, except for a project with commands or modules of its own (`<prebuild>`, `<postbuild>`, `<module>`), which is built on every run.
- With more than one worker, a mutant is much less likely to be `Killed` by a test that only failed because other copies of the tests were running. When the round before the first mutant names a test as unreliable under load, each kill is run again at once against the class of the test that failed. If nothing fails that time, hxmutate says `hxmutate: 1 more test is unreliable under load: media.FadeTest.testFadeOut` and runs the mutant alone at the end. Copies of a test that share a file fail together, and can fail that second run too, so each test class that killed a mutant then runs once more with no mutant, on every worker at once; the mutants killed by a test that fails there are run alone as well. A mutant that is killed there too gets one more run with nothing else running, and that run decides. A test the program crashes in counts as a test that failed: two copies of a test that share a file can crash each other. On Lime's unit tests, six of 43 sampled mutants were reported `Killed` that survive with one worker. A project whose tests all stand the load runs as before.
- When the tests fail with no mutant active, the error gives the exit status. With utest it also names the tests that failed (the first ten, and how many in all) and the test the program stopped in, or says that no test failed. On Lime's tests, utest's warnings made the exit status 1 with every test passing, and the old message didn't show it.
- With more than one worker and `perTest`, a test that runs out of time, or that fails and is unreliable under load, no longer makes all the mutant's tests run again at the end. It is set aside, the other tests go on at once, and at the end only the tests set aside run again. A mutant whose tests take 47 seconds, with one doubtful test of 3 seconds, is checked in 3 seconds. After three timeouts a mutant's run stops, and the first of the three is checked first.
- A `tests` list with only `!` patterns, such as `["!media.OpenALTest.*"]`, runs every other test. It used to run none, and the run stopped at the baseline.
- A `tests` pattern may name the build (`unit:math.*`) when `builds` has only one. It used to match nothing.

### Fixed

- A run of many `builds` no longer stops without a message. Each build kept its own copy of the list of mutants, about 3 KB a mutant, though builds over the same sources list the same ones, and on Neko on Windows the program stops dead at a heap of about 1.75 GB. OpenFL's 26 builds of 21,600 mutants got there at the 24th. A mutant is now kept once, whatever the number of builds.
- On macOS, a mutant that Haxe accepts and clang rejects gets clang's message and the Haxe line as its `statusReason`, as it does on Windows and Linux. hxcpp prints the first line of a failed compile after `Error: `, and with clang that line is the error, which hxmutate didn't read.
- On Neko, a mutant in a class's `__init__` no longer makes the baseline fail with `Invalid call`. Recording what the tests reach used `Std.int`, which on Neko needs `Math`, and `Math` isn't ready when `__init__` runs. Found on Lime's `CFFI.hx`.
- Building the tests while hxmutate runs no longer gives wrong results. With a plain hxml both write the same file, so the mutants after that ran against a program without them: all `Survived`, or all `Killed`. hxmutate now stops with an error that names the file, and the next run continues.
- When the tests can't start any more, whatever the mutant, hxmutate stops with an error. It used to give every mutant left `Killed`.
- hxmutate's test runs are no longer stopped under it when the command that checks whether hxmutate is still running gives no answer.
- When a run is stopped, hxmutate ends only what it started. It used to end every process number on its list, and Windows may have given such a number to another program by then.
- On Windows, a run whose console is gone, as when the tool that started it ends every process under it, no longer leaves test runs and a hidden hxmutate process behind.
- A result whose new code has several lines, such as `n -= switch ...`, is printed on one line, as it is in `--list` and `survivors.txt`.
- With `tests` patterns and thousands of tests, hxmutate no longer takes many minutes after the baseline to work out which tests each mutant needs: 16 seconds instead of 22 minutes for Lime's unit tests. Each test run starts sooner too, by up to several seconds.
- A mutant that never ends is stopped much sooner in a slow test suite. With utest, each test has a time limit of its own, worked out from its time in the baseline as the run's limit is. Such a mutant used to run until the limit for all its tests, and then three times that.
- `mutation.json` is valid JSON when a mutant's code holds a control character, such as the one in `split("\x1f")`.

## 0.9.2 - 2026-12-17

hxmutate has a StringLiteral mutator, off unless asked for, and spends less time on runs that time out.

### Changes you will see

- With more than one worker, a run stopped at its limit is no longer run again at three times the limit while the other runs go on: it is a `Timeout`, and the check alone at the end runs it once, with three times the limit. The verdicts are the same, and a mutant that never ends is stopped twice instead of four times. With one worker a stopped run still gets its second try.

### Added

- StringLiteral turns a string into `""`, and `""` into `"hxmutate"`. A string with interpolation (`'id-$n'`) becomes `""` too. It is off unless asked for: add `"StringLiteral"` to `mutator.includedMutations`. `mutator.excludedMutations` takes the name as well. It leaves a `case` pattern, a default value, an `inline` variable, a metadata argument and the code string of `__js__`, `__cpp__` and `Syntax.code` calls as written.

## 0.9.1 - 2026-12-16

hxmutate now says more when a first run goes wrong or takes long, adds `#if` conditions to survivors files, and cleans up after itself.

### Changes you will see

- The line after the baseline no longer guesses a time: `hxmutate: 3219 mutants to run`. Once twice as many runs as there are workers have finished, hxmutate prints `hxmutate: about 4 min left, not counting timeouts`, from the pace of those runs. Before, it priced every run at a whole baseline run, which on Feathers UI said about 1 h 6 min for a run of about 1 min 50 s. A run with fewer runs than that gets no estimate.
- Nothing hxmutate makes is left in the system's temporary folder when a run ends. Before, a run could leave a `hxmutate-watch-<pid>` folder there, with files in it, when the process that stops test runs was itself stopped.
- On Windows and macOS, a Lime build says once, before the baseline, that each test run opens a window, and that `env` with `SDL_VIDEODRIVER` set to `dummy` runs without one. It says nothing when `env` sets `SDL_VIDEODRIVER`, when `run` is given, for `html5`, or on Linux.
- hxmutate prints `hxmutate: building the tests` before the build and `hxmutate: running the tests without mutants` before the baseline, so a long build isn't silence. With `builds` the build is named: `hxmutate: building unit`.
- The line about files that `mutate` matches but the test build doesn't compile now lists up to ten of them, one to a line, then `and N more`. With one file it names it: `hxmutate: 1 file matches mutate but is not in the test build: src/ui/DeviceUtil.hx`.
- An unknown field `exclude` in `hxmutate.json` now says how to leave files out: start a pattern in `mutate` with `!`, such as `"!src/ui/Scroller.hx"`.

### Added

- A line of `survivors.txt` ends with the `#if` condition its file, function or mutant is compiled under, such as `(only when !flash)`. `--shard` parts and `merge` show the same, and each mutant in `mutation.json` has `onlyWhen`.
- With `builds`, `--only` tests the mutant in every build that compiles it, one that another build killed included, and prints its status for each build.
- A run in parts (`--shard K/N`) writes `survivors-KofN.txt` beside `mutation-KofN.json`, and `merge` writes `survivors.txt` in `--out`, so a CI job can show the survivors of each part and of the whole run without splitting the list itself. Each mutant in `mutation.json` now carries `functionName`.

## 0.9.0 - 2026-12-14

hxmutate now takes a config file by name, leaves files out of `mutate` with `!`, splits a run over several machines and merges the reports, and reuses results for code that hasn't changed. It also fixes two things found on Lime's tests.

### Changes you will see

- Tests that run guarded code on several threads at once, such as Lime's `Promise` and `Future` tests on Neko, no longer fail in the baseline with `$ablit`. Coverage is recorded in slots made before the tests start, so no array grows while they run.
- A `Bool` that is null, such as an unassigned static on Neko or a `Null<Bool>`, now behaves as it does without hxmutate in `!x`, `a && b` and `a || b`. Before, mutating such a file could change the program with no mutant active: with Lime's `HXProject.hx` in `mutate`, the baseline failed.
- A run stopped under 0.8.0 starts over, as it does for any new version.

### Added

- `--config FILE` reads the configuration from FILE instead of `hxmutate.json`. A missing or unreadable FILE is an error that names it. Each config file keeps its own saved results, so a run with one never continues, or starts over, a stopped run of another.
- A `mutate` pattern that starts with `!` leaves out the files it matches, in `hxmutate.json` and with `--mutate`. A pattern that matches no file is named in a warning: `hxmutate: warning: "!src/Macro.hx" in mutate matches no file`.
- A baseline that runs past `dryRunTimeoutMinutes` with utest now names the last test that started: `...(dryRunTimeoutMinutes); the last test to start was app.FutureTest.testWaitForAll`.
- `--incremental`, or `"incremental": true` in `hxmutate.json`: a finished run keeps every result in `.hxmutate/incremental.json`, and the next run reuses a result when the mutant, the text of its function, the tests that reach it with the file of each test class, `hxmutate.json` and hxmutate's version are as they were. The summary says `hxmutate: 3219 mutants: 3190 results reused, 29 to run`. `--force` with it runs every mutant again. A function that a test only calls can change with the mutants of its caller keeping their results, so take a release score from a run without `--incremental`.
- `haxelib run hxmutate merge FILE... --out DIR` merges report files, such as the parts of `--shard`, into `mutation.json` and `mutation.html` in `DIR`, prints the summary, and checks `thresholds.break` from `hxmutate.json` in the current folder. A mutant in several files takes the first of `Killed`, `Timeout`, `Survived`, `NoCoverage`, `Ignored`, `CompileError` that any of them gives it, with the tests of all of them. Files whose source differs for one file name are an error that names the file.
- `--shard K/N` runs the Kth of N parts of the mutants: the mutants whose id, read as a number, leaves the remainder K - 1 when divided by N. A part builds, runs the baseline, writes `mutation-KofN.json` and no `mutation.html`, and doesn't check `thresholds.break`. `--list` with `--shard` lists the part.

## 0.8.0 - 2026-12-13

hxmutate now tests JS in a browser, and fixes five things found in 0.7.0.

### Changes you will see

- The README says that a `tests` pattern with a build name (`unit:math.*`) leaves the other builds' tests whole, so they all still run.
- The README says that `(timeouts took N)` is the sum over the workers, so it can be longer than the run.
- A baseline that passes with no test reported now goes on after its warning, as `projects.md` says, with the default `perTest` too. Each mutant is `NoCoverage`, since no test reaches it. Before, the warning was followed by `error: the baseline recorded no coverage` and exit status 2.
- With `builds`, the line before the first mutant counts mutants, as the run does: `hxmutate: 5 mutants to run, up to 10 runs, about 5 s, not counting the build or timeouts`. Before, it said `10 mutants to run`.
- A file that a stopped test program still holds no longer ends the run with `can't remove ...: std@file_delete` on Windows: hxmutate waits for it for up to 30 s, not 2 s.
- A run stopped under 0.7.0 starts over, as it does for any new version.

### Added

- JS in a browser: a Lime project with `lime.target` `html5` is built once with `lime build html5`, and its output folder is served on a free port of `127.0.0.1`. The baseline and each mutant open `index.html?hxmutate=ID` in headless Chrome or Edge, on a profile folder of its own. The mutant's id is read from the address, and utest's adapter sends each test's result, the coverage and the end of the run back to hxmutate. A failed test, an uncaught page error or an unhandled promise rejection fails the run; a run that hasn't ended by its time limit is `Timeout`. Each run's browser is stopped with everything it started, and none is left when hxmutate exits. A browser build needs utest, and says so when it has none.
- A plain `-js` hxml in a browser: `page` in `hxmutate.json` (in each build with `builds`) names the page to open, relative to `dir`, and the build is served from the page's folder as Lime's `html5` is. Without `page`, `-js` still runs on Node. `page` is an error, exit status 2, with `lime` or `run`, with an hxml that has no `-js` line or has `--cmd` lines, and when the `-js` file is outside the page's folder.
- `browser` in `hxmutate.json`: the browser program, a name on the `PATH` or a path. Without it hxmutate uses Chrome, else Edge, from their usual folders or the `PATH`.
- `lime.target` `html5`, also in `builds`: `neko` and `html5` builds of the same Lime project give one report.

### Not yet

- HashLink.

## 0.7.0 - 2026-12-12

hxmutate now tests several test programs in one run, handles projects with their own setup, and is more exact about what it mutates.

### Changes you will see

- The line before the first mutant says what its time estimate leaves out: `hxmutate: 1053 mutants to run, about 18 s, not counting the C++ build or timeouts`. When there were timeouts, the summary ends with how long they took: `(timeouts took 9 min 20 s)`.
- Mutants that are checked alone at the end (timeouts, and mutants killed by a test that fails under load) go a quarter of the workers at a time, at least one, instead of one at a time. A run with many timeouts finishes much sooner.
- Some mutants that were `CompileError` are no longer made: a block that ends in `return` with a value or in `throw`, when that is how its function ends, is not emptied, and `*=` and `/=` are not swapped when the right side is `1` or `-1`. You get fewer mutants.
- Code that a macro wrote with a position of yours has no mutant. Before, such a mutant could be `CompileError` or could never be killed.
- A mutant's text in the report, in `survivors.txt` and in the progress lines is the code of the branch that was compiled, without the `#if`, `#else` and `#end` lines.
- A compile error that is away from any mutant no longer leaves out a whole function or file. hxmutate finds which of its mutants cause it, and only they are `CompileError`.
- When a macro fails on a mutated file and the compiler doesn't name a mutant, hxmutate finds the file, makes its mutants `CompileError`, and goes on. Before, the run stopped.
- A baseline that passes with no test reported gets a warning before the first mutant, with a test framework hxmutate knows.
- A run stopped under 0.6.0 starts over, as it does for any new version.

### Added

- `builds` in `hxmutate.json`: several test builds in one run and one report, each with its own `name`, `dir`, `hxml` or `lime`, and `run`. A mutant runs against the tests of every build that reaches it, and has the first status any build gives it. Test names start with the build's name and a colon (`unit:math.Vector2Test.testAdd`), in the report and in `tests` patterns.
- `prepare` in `hxmutate.json`: a command that runs once in `dir` before the build. With `builds`, each build can have its own.
- `env` in `hxmutate.json`: environment variables for the build and for every test run, such as `{"SDL_VIDEODRIVER": "dummy"}` to run a Lime test program with no window.
- `--help` and `-h` print each option with one line about it.
- hxcpp is tested with libhxcpp 6.0.4, the maintained hxcpp (`haxelib install libhxcpp`, then `haxelib run libhxcpp setup`). CI builds with it on Windows and Linux.

### Not yet

- JS in a browser (Lime's `html5`).
- HashLink.

## 0.6.0 - 2026-12-10

hxmutate now tests on hxcpp, on JS with Node, and on Lime's native targets.

### Changes you will see

- Mutant ids are the same as in 0.5.0, so `--only`, `ignore`, the reports and `survivors.txt` need no change. What changed is the number a mutant has inside the build (`Active.is(N)`, the number in the coverage file): it is made from the mutant's file, function, mutator and text, and no longer counts the mutants before it. You don't use that number. A run stopped under 0.5.0 starts over, as it does for any new version.
- An hxml with `-cpp` or `-js`, and a Lime project with `lime.target` `windows`, `linux` or `mac`, used to be rejected. They run now.
- An hxml with `-js` and another target is an error.

### Added

- hxcpp: an hxml with `-cpp DIR` is built once, by Haxe and then the C++ compiler. A test run is the hxml's `--cmd` lines, or the program hxcpp built in `DIR`.
- C++ that doesn't compile: when the C++ compiler rejects a Haxe file's code, every mutant of that file is `CompileError`, with the compiler's first message as the reason, and the build is tried again without them. C++ that fails with no mutant in it stops the run and shows the compiler's errors.
- Building again: a second run compiles only the C++ that changed. The objects stay in the `-cpp` folder, or in `.hxmutate/build/<target>/obj` for Lime.
- JS on Node: an hxml with `-js FILE` is built once, and a test run is the hxml's `--cmd` lines, or `node FILE`. The project needs no extra library for it. Without `node` on the `PATH`, hxmutate stops and says so.
- Lime: `lime.target` can be `windows`, `linux` or `mac`, on the machine of that name. Any other target, or a native one on another machine, stops with exit 2. Windows is tested, Linux is tried in CI, and mac has not been tried.
- CI builds hxcpp with MSVC on Windows and g++ on Linux.

### Not yet

- JS in a browser (Lime's `html5`).
- HashLink.
- One report across several targets.

## 0.5.0 - 2026-12-09

hxmutate now carries on a stopped run, and checks results that load could have caused.

### Changes you will see

- With several workers, the tests run on every worker at once before the first mutant. If one fails only under that load, you get a line naming it, or the workers are halved.
- A `Timeout`, or a mutant killed by a test that fails under load, is run again alone at the end. Its new status replaces the old one, so you may see fewer timeouts.

### Added

- A stopped run is continued by the next run: results are saved in `.hxmutate/saved.jsonl` as each mutant finishes. It carries on only if the version, `hxmutate.json`, `--mutate`, `--tests`, `--only` and the compiled files are the same. Otherwise it says what changed and starts over.
- `--fresh`: start over, whatever is saved. A finished run removes the saved results.

### Fixed

- hxmutate gives back the caller's folder and environment when it stops on an error.
- A file hxmutate deletes is tried again for 2 seconds, since Windows can hold a file for a moment. Before, a run with several workers could stop with `std@file_delete` and no report.

## 0.4.1 - 2026-12-09

### Fixed

- On Linux, a test run stopped at its timeout, or by Ctrl-C, now takes everything it started with it. Before, the processes the tests started kept running.

## 0.4.0 - 2026-12-06

hxmutate now tests several mutants at once, builds Lime projects, and has more mutators.

### Changes you will see

- More mutators are on, so you get more mutants. Some of them don't compile, and are reported as `CompileError`.
- A mutant that doesn't compile is left out more narrowly: its own place first, and the whole function only if that isn't enough.
- ArithmeticOperator is off unless you ask for it with `mutator.includedMutations`.
- Mutants are tested several at once. The report and the progress lines are the same whatever the number.

### Added

- Lime projects: `lime` in `hxmutate.json` in place of `hxml`. hxmutate builds once with `lime build`, into `.hxmutate/build/`, so your own build is untouched. Only the `neko` target for now.
- `concurrency` and `--concurrency N`: how many mutants are tested at once. The default is half your logical processors.
- `HXMUTATE_WORKER`: the number of the worker a test run is on, from 1 to `concurrency`.
- UnaryOperator, UpdateOperator, AssignmentOperator and BlockStatement.
- `mutator.excludedMutations` turns mutators off. `mutator.includedMutations` turns on the ones that are off unless asked for.
- Ctrl-C stops the test runs and prints how many mutants have results.

### Changed

- A test run that times out is stopped with everything it started, not just the test program.

### Fixed

- A crash on a project folder with paths past Windows' longest path.
- A compile error in a file named through a relative class path (`-cp ../../src`) no longer stops the whole run.
- A `haxe.exe` left running after a timeout, when `haxe` is a `.cmd` shim.

## 0.3.0 - 2026-12-06

hxmutate now knows which tests reach each mutant, and runs only those.

### Changes you will see

- The summary line has a `no coverage` count, and the score has a second number: `mutation score: 37.5% (72.7% of covered)`. The first still counts unreached mutants as missed. `thresholds.break` uses the first.
- Code no test reaches is no longer run. Those mutants are `NoCoverage`.

### Added

- `coverageAnalysis`: `off`, `all` or `perTest` (the default). utest is found with no setup.
- `testSelection`: run whole test `class`es (the default) or single `method`s.
- `tests` and `--tests`: run only tests whose names match.
- `ignoreStatic`: skip mutants reached only outside tests.
- `ignore`: skip mutants by id, with a reason. They are reported as `Ignored`.
- `survivors.txt` in the report folder, listing what to look at, with the tests that reach each mutant.
- `--only ID`: test one mutant again, with no report.
- `coveredBy` and `killedBy` for each mutant in `mutation.json`.

### Changed

- A mutant's run stops at its first failing test.
- The time limit comes from the tests the mutant runs, not the whole suite.
- A mutant that runs no test is run again against every test.

## 0.2.0 - 2026-12-05

First release on haxelib.

### Changes you must make

Only if you used 0.1.0 from source:

- Mutant ids are now 12 hex digits instead of numbers, so an old `HXMUTATE_ACTIVE=17` won't match anything. `haxelib run hxmutate --list` shows the new ids.
- `mutation.json` has a new `framework` field. If something that reads the report rejects unknown fields, it needs to allow this one.

### Added

- `--version`, `--list` and `--mutate`.
- `dir`, `run` and `dryRunTimeoutMinutes` in `hxmutate.json`.
- Neko test builds. An hxml with `-neko` is compiled once with every mutant in it, which is much faster than `--interp`.
- Mutants that don't compile are reported as `CompileError` instead of stopping the run.
- An estimate of how long the run will take, and a count of matched files that the test build never compiles.
- On Windows, `haxe.cmd` and `haxe.bat` shims work.

### Changed

- A timeout gets a second try at three times the limit before it counts, so a busy machine doesn't turn survivors into timeouts.
- Fewer pointless mutants: none for `while (true)`, for conditions that are already `true` or `false`, for code that assigns a variable inside a condition or after `&&` or `||`, and none inside string interpolation.

### Fixed

- A compile error that the compiler reports away from the mutant no longer stops the run.
- A `while (true)` loop that returns from inside no longer breaks the build with "Missing return".
