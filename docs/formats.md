# Formats

The parts of hxmutate meet in files, environment variables and one compiler flag, never in each other's code (`design.md`, section 4, "The parts"). This file says what each one holds. **Built** means the code does it today and the named module is where it lives; **planned** means a later item creates it: describe it as written here, and change this file in the same landing.

| Between | Format | State |
| --- | --- | --- |
| user → runner | `hxmutate.json` | built: `runner/Config.hx` |
| runner → mutator | the settings file | built: `MutatorSettings.hx` |
| mutator → runner | the manifest | built: `Manifest.hx` |
| mutator → runtime | the id table, a build resource | built: `rt/Env.hx`, `Guard.hx`, `rt/Active.hx` |
| runner → runtime | environment variables | `HXMUTATE_ACTIVE` and `HXMUTATE_COVERAGE` built (`rt/Env.hx`); the rest planned |
| compiler → runner | errors that name a mutant | built: `runner/CompilerErrors.hx` |
| runner → user | the report | built: `runner/Report.hx`; `survivors.txt` beside it: `runner/Survivors.hx` |
| runtime → runner | the coverage file | built: `rt/Coverage.hx`, `runner/CoverageFile.hx` (the test adapter that calls it is F2's) |
| runner → runner | saved results | built: `runner/Saved.hx` |

## hxmutate.json (built)

The fields, their defaults and their errors are in `hxmutate.md`, "Configuration". `runner/Config.hx` reads them into `Config.Settings`; the module's fields are in groups (build and run, mutate, timing, result), so an item adds a field inside its group. A field not in `known` is an error naming it.

### `builds` (built)

`builds` takes the place of `hxml`, `lime`, `dir`, `run` and `page`: a list of `{"name", "dir", "hxml" or "lime", "run", "page"}` (`builds.md`; `Config.BuildSettings`). `Config.expand` turns the settings into one `Settings` per build (its own `dir`, `hxml`, `lime`, `run`, `page`, the other fields shared, `tests` the patterns that apply to it: `Config.testsFor`). A project with no `builds`, or one entry in it, is one build with no name; with more, a name is a letter, digit, `_`, `.` or `-`, and a `tests` pattern `NAME:PATTERN` is for that build. `runner/Runner.hx` makes a `Builds.Session` of each build: its plan, its mutants, its baseline and what it reached.

- **`prepare`** (`projects.md`): a build's own `prepare` runs once in the build's `dir` before it is built (`Runner`, with `Setup.prepare`); a build with none runs the top-level one, in its own `dir`. `env` is shared.
- **Folders:** with several builds each has its own working folder, `.hxmutate/NAME/` (`Plan.workDir`; `Plan.workRoot` is `.hxmutate`), with the settings file, the manifest, `coverage.txt`, the tests and results files, and a kept build. `saved.jsonl` is in `.hxmutate/`; with `--config FILE` the working folder is `.hxmutate-STEM-HASH/` (`Config.workFolder`), so each config file has its own saved results.
- **The mutants** are the union of the builds' manifests, by id (the id is made from the source, so a place has one id in every build): `Builds.union`, in the order of one manifest (file, then position). A mutant is `CompileError` only if every build that has it left it out.
- **The runs:** the builds are run one after the other, in the file's order. A build runs each of its mutants that it compiles, wasn't left out of, and its baseline reached (with `coverageAnalysis` `off`, all), except one an earlier build killed. Progress lines start with the build's name and a colon.
- **One status** (`Builds.merge`): the first of `Killed`, `Timeout`, `Survived`, `NoCoverage`, `Ignored`, `CompileError` that any build gave; its reason, `duration` and `killedBy` come with it. `coveredBy` is the tests of every build that reach the mutant, `killedBy` the one that failed.
- **Test names** with several builds are `NAME:pack.Class.method` in `coveredBy`, `killedBy`, `testFiles` (under the class's file, both builds' tests) and the `tests:` column of `survivors.txt`. Inside a build they are unchanged: the adapter, the coverage file and the results files never see the prefix.
- **Saved results:** a line has a `build` field (none in a project of one build), and the first line's `files` are those of every build.

## The settings file (built)

Written by `Build.hx` into the working folder as `settings.json` before each compiler run; read by `Mutator.apply()`. Its path reaches the compiler as `-D hxmutate_settings=FILE`, and the mutator is started by `--macro hxmutate.Mutator.apply()` (`Plan.hx` builds that command line). Typed as `MutatorSettings.MutatorSettingsData`:

```json
{"root": "C:/p", "mutate": ["src/**/*.hx"], "manifest": "C:/p/reports/.hxmutate/mutants.json", "exclude": ["src/A.hx|60|65|EqualityOperator|0"]}
```

- `root`: the project folder, absolute, forward slashes. File names in the manifest are relative to it.
- `mutate`: glob patterns, matched against project-relative paths (`Glob.hx`).
- `manifest`: where the mutator writes the manifest.
- `exclude`: mutant **keys** (below) to leave out. The runner grows this list between compiler runs; a mutant on it is still listed, with `excluded: true`, and has no guard.
- `reads` (optional): where the mutator writes the list of files the compiler read (below). Set for a build that can be kept; a mutant's run with `--interp` doesn't write it.

The working folder is `.hxmutate/` in the project folder (`hxmutate.md`, "Working files"); the runner removes it on every exit except a run that is stopped or fails, which keeps the saved results (below). Planned: C1 may add what the ladder needs (a function or file to leave out).

## The manifest (built)

Written by `Guard.finish` when typing ends (`Context.onAfterTyping`); read by `Build.hx` through `Manifest.read` and `Manifest.readData`. One entry per mutant, in the order they are run and reported (file path, then position), and the files the build compiled. Typed as `Manifest.ManifestData`:

```json
{"mutants": [{"id": "b35f972822f6", "index": 0, "key": "src/Calc.hx|47|56|EqualityOperator|0", "file": "src/Calc.hx", "mutatorName": "EqualityOperator", "replacement": "age > 18", "location": {"start": {"line": 5, "column": 10}, "end": {"line": 5, "column": 19}}, "excluded": false, "function": {"name": "Calc.isAdult", "first": 4, "last": 6}}],
 "files": [{"file": "src/Calc.hx", "hash": "3dffaa991b6f6f9a33871d3faaf133fe5fb1fdf4"}]}
```

- `index`: the mutant's number in the build, the `n` of its guard `Active.is(n)`; -1 for a mutant that was left out. It is made from the mutant's file, function, mutator and text (28 bits, not 0, 1, 2…), so that an edit to one function changes the code of its own file only and a compiled build compiles little again. Don't rely on its size or order. The coverage file marks indices, and the manifest turns them into ids.
- `id`: the mutant's name in the report and in `HXMUTATE_ACTIVE`: 12 hex digits, the start of the SHA-1 of six values made from the source (`hxmutate.md`, "Ids"; `Guard.finish`). Every module treats an id as an opaque string.
- `key`: `FILE|START|END|MUTATOR|N`, START and END byte offsets, N the variant's place among the mutants at that expression. It names a place, so a place that the build compiles many times has one key (and one mutant). It is what compiler errors and `exclude` name; `CompilerErrors` finds it in the compiler's output.
- `location`: line and column of the original code, both from 1, the end exclusive.
- `excluded`: true when `exclude` named the key.
- `function`: the field the mutant is in: `name` is `pack.Type.field` (`new` for a constructor; for a class a macro copied, the type the code is written in), `first` and `last` the lines of its own `file`, from 1, inclusive. It is `fn` in `Manifest.ManifestEntry`, `function` being a keyword.
- `files`: every file of the project folder that the build compiled (the files of the typed types, and the files with mutants), project-relative, sorted, with the SHA-1 of its bytes in 40 hex digits. The runner counts the files `mutate` matches that are not in it, and says so (`hxmutate.md`, "Files outside the build").

Mutants exist only for code in its own place: a position in the same file as the field it is compiled in, between the field's start and end (`Guard.enter`, `Guard.make`). Code a macro wrote or brought has no mutant, and neither has code typed in the macro context (`Mutator.build`).

### The id table

The mutator embeds the build resource `hxmutate_ids` (`Env.IDS_RESOURCE`): `ID=INDEX,ID=INDEX,…`, an id and the build index of its mutant, for each mutant not left out. A guard in the code is `hxmutate.rt.Active.is(INDEX)`, and `INDEX` is the same in every copy of the code. `Active` reads `HXMUTATE_ACTIVE`, looks the id up in the table (`Active.lookup`) and compares indices. An id that isn't in the table activates nothing.

### The guards

`Guard.make` writes each mutant's guard so that no operand of the code appears twice in it, and marks it `@:hxmutate` so that code a macro copies with its guards in it isn't guarded again:

| Original | Guard |
| --- | --- |
| `a == b`, `a != b` | `(a == b) != is(n)` |
| `!x` | `(!x) != is(n)` |
| `a && b` | `{ var t = a; (is(n) ? !t : t) ? b : t == true; }` |
| `a \|\| b` | `{ var t = a; (is(n) ? t : !t) ? b : t == true; }` |
| `a < b` and the other three | `is(n) ? a <= b : is(m) ? a >= b : a < b`; when `a` or `b` holds a guard, both go into variables first, except a literal |
| a condition, `true`, `false` | `is(n) ? true : is(m) ? false : cond` |

### A mutant's position

Every replacement is given a position in the file `hxmutate-mutant[KEY]` (`Guard.MUTANT_FILE`), so an error in it reads `hxmutate-mutant[KEY]:1: character 1 : MESSAGE` and `CompilerErrors.inMutants` finds the key. Errors anywhere else are not placed by this; the ladder (C1) deals with them. The guards of `==`, `!=`, `!x`, `&&` and `||` (the first four rows of the table above) have no replacement written out, so an error in one is not at a mutant; for those operators the mutant type-checks whenever the original does.

## The kept build

A build is kept in `kept/` of its working folder (`.hxmutate/kept/`, with several builds `.hxmutate/NAME/kept/`) as soon as it is made (`runner/Kept.hx`), and stays when the working folder is cleaned (`Saved.clean`, a finished run, a failed one). The folder holds `mutants.json` and `settings.json` (the manifest and the settings file of the last compile, with the mutants left out), `framework` when the build had one, and `kept.json`:

```json
{"kept": 1, "key": "SHA1", "reasons": {"KEY": "compiler message"}, "reads": [{"f": "C:/p/src/Calc.hx", "s": 120, "m": 1766000000000, "h": "SHA1"}], "outputs": [{"f": "C:/p/bin/test.n", "s": 4096, "m": 1766000000001}]}
```

- `key`: the SHA-1 of hxmutate's version and the modification time and size of its own sources (`Plan.lib`), `haxe --version`, the compiler's command line and the `env` of `hxmutate.json`, the settings file as it begins (`Build.settings`, so `mutate` and the mutators), the bytes of the hxml files and `-resource` files (`Plan.inputs`), and what `haxelib path` says of the `-lib`s of the hxml (`Plan.libs`: versions, `haxelib dev` folders, dependencies; one process; when it fails the build is made again and not kept). A new `kept.json` is written last, and the old one is deleted before a build starts.
- `reads`: `reads.json` of the working folder, written by the mutator as the build is typed (`Reads.write`): every file the compiler read, and every `.hx` file under each class path but the standard library's and hidden folders (a macro is typed apart from the program, so its file isn't among the program's types; this counts more than it needs, on purpose), as absolute paths with its size (`s`, -1 for a file that was not there: an `import.hx` that could apply and doesn't exist), its time in milliseconds (`m`; whole seconds, since the compiler gives fractions and Neko doesn't; -1 for a file written within two seconds of being read, whose bytes then decide) and its SHA-1 (`h`; none for the standard library, which the compiler's version stands for). A file is as it was when its size and time are, or else when its bytes are.
- `outputs`: the file the build wrote (`Plan.output`), which must have the same size and time.
- `reasons`: the compiler's message for each mutant left out, by the mutant's key, for its `statusReason`.

A Lime build is kept the same way, with these differences (`runner/LimeInputs.hx`):

- its place in the `key` is one hash of: every file `lime update` writes for the project (run with `--app-path=.hxmutate/update`, read and deleted; it compiles nothing and takes a second or two), so the project file, the assets, the templates and the resolved hxml; the files those name (embedded assets, `-resource` files); the files the project file and the project files it includes name (icons, dependencies, templates); `~/.lime/config.xml`; `haxelib path` of `lime`, `hxcpp` for a native target, and any `-lib` in the hxml; and for each library on the class path its `haxelib.json`, `include.xml`, tools, and the size and time of everything in `ndll/`, `templates/` and `dependencies/`;
- `outputs` is every file of `.hxmutate/build/` but `<target>/obj/` (`Lime.built`). That folder stays beside `kept/` as long as `kept.json` does. Files the last run's tests left there are deleted when the build is used again;
- there is no key, and the build is made on every run, when `lime update` fails, when a project file has `<prebuild>`, `<postbuild>` or `<module>` or a `${...}` in the path of an include, icon, dependency or template, when Lime would pick a project file by a name of its own, or with `-rebuild` or `-watch` in `lime.args`.

The key is worked out before the build, so a change made while it builds isn't taken for part of it. `--fresh` doesn't look at the kept build, and the build it makes replaces it.

## Environment variables

| Variable | Set by | Read by | State |
| --- | --- | --- | --- |
| `HXMUTATE_ACTIVE` | runner, before each test run | `rt/Active.hx` | built. A mutant's id; unset or empty: none. `none` is a run with no mutant that is still a mutant's run in every other way: the load round (`runner/Load.hx`), which does not stop at its first failing test (`Env.NO_MUTANT`) |
| `HXMUTATE_COVERAGE` | runner, for the baseline only | `rt/Coverage.hx` | built. A file the runtime appends to; unset or empty: nothing is recorded |
| `HXMUTATE_TESTS` | runner | the test-framework adapter | built (`rt/UtestAdapter.hx`): a file of test patterns, one per line, the tests this run executes; unset or empty: all |
| `HXMUTATE_RESULTS` | runner | the test-framework adapter | built: a file the adapter appends to, one line per test that ran (see "The test framework's adapter") |
| `HXMUTATE_WORKER` | runner | the tests | built: the worker's number, from 1 to `concurrency`; the baseline's is 1 |

The `env` of `hxmutate.json` (`projects.md`) sets more variables, for the build and for every test run: `Setup.environment(env, run)` puts the run's own over them, and `Plan.runTests` and `Build` hand the result to `Exec.run`. `prepare` is run once by `Setup.prepare(dir, command, env)`, before the plan is made.

A mutant's run gets its variables through `Exec.run`'s `env`, set only while its process starts (`Exec.starting`), since several runs start at once. Each worker has its own files in `.hxmutate/`: `tests-W.txt` and `results-W.txt`; the baseline's are `tests.txt` and `results.txt`, and the `tests` patterns are in `filter.txt`. A compile with `HXMUTATE_ACTIVE` set (a mutant's run on `--interp`) writes neither the manifest nor `framework` (`Guard.mutantRun`).

The names are constants in `rt/Env.hx`; the runner uses them from there. A new variable gets a constant there and a row here.

## The compiler's errors (built)

`runner/CompilerErrors.hx` turns the compiler's output into errors: `{key, at, trace, message}` (`CompilerErrors.parse`). The same errors come out of `classic` (`FILE:LINE: characters A-B : MESSAGE`), `indent` (the same, with the lines that follow an error indented) and `pretty` (`[ERROR] PLACE`, a code excerpt, `| MESSAGE`, and `->  FILE:LINE:` for each place in the call trace) reporting, so `-D message.reporting` in the hxml makes no difference. Colour codes are removed first; warnings are not errors.

- `key`: the error is in a mutant's replacement (its position's file is `hxmutate-mutant[KEY]`, above). Then `at` is null.
- `at`: the file and line the compiler reported it at, as it wrote the file (relative to the project folder, or absolute for the standard library).
- `trace`: the further places its lines name (`Called from here`, `... For function argument`): where a macro that failed was called from.
- `message`: its first line.

`runner/Build.hx` leaves out mutants by the ladder of `hxmutate.md`, "Type safety", and gives each mutant it leaves out `MESSAGE (at FILE:LINE)` as its `statusReason` (a mutant named by its own error has `MESSAGE` alone):

1. an error with a `key` leaves out that mutant;
2. an error with a place `at` inside a function that has mutants leaves out the mutants of that function;
3. else the first file with mutants among `at` and `trace` leaves out all its mutants;
4. else one more build with `mutate` empty (no mutant): if it fails the run stops with `the test build doesn't compile`, if it passes with `a mutant breaks the test build and the compiler doesn't say which`.

Rung 2 asks the mutants for their function: **an entry may have `"function": {"name": "pack.Type.field", "first": LINE, "last": LINE}`** (lines of its own `file`, from 1, inclusive: the planned B1 field). An entry without it gets the function found by scanning the file's text for the outermost function with a braced body that holds the mutant's line, so the ladder works with a manifest that has no function. Rungs 2 and 3 read the manifest the failed build wrote: the mutator writes it when typing ends, errors or not; when there is none, only rung 1 and rung 4 apply.
## The report (built)

`reports/mutation.json` in the mutation-testing-report-schema format, version 2, and `reports/mutation.html` showing it. Built by `runner/Report.hx` from `MutantResult`s (`id`, `file`, `mutatorName`, `replacement`, `location`, `status`, optionally `statusReason` and `duration`). The summary lines and the score are in the same module. `duration` (milliseconds) is the run that decided the status: for a mutant stopped at the limit, the second run at three times the limit (thread 60fec781e6c4); for a kill that was confirmed (`Load.confirm`), the second run, of the failing test's class alone, and `killedBy` is the test that failed in it; for a mutant checked alone, its last run. A `MutantResult` also has `endedIn`, the test a killed mutant's program ended in the middle of (a `start` line with no `test` line in the worker's results file): `runner/Load.hx` treats it as the test that failed, and the report doesn't have it, only the `statusReason` `exit status N, no test failed`.

With `perTest` and tests recorded (`runner/TestFiles.hx`, `coverage.md`, "Tests in the report"): the report has a top-level `testFiles` (each test's class file, `math/Vector2Test.hx`, with `{"tests": [{"id": NAME, "name": NAME}]}`); each mutant has `coveredBy`, the tests that reach it; a Killed mutant has `killedBy`, the test that failed first (from `HXMUTATE_RESULTS`), or else its `statusReason` is `exit status N, no test failed`. Without `perTest` none of these is written.

## A part's report

`--shard K/N` (`runner/Shard.hx`, `incremental.md`) writes `reports/mutation-KofN.json` in the format above, with the part's mutants only, `survivors-KofN.txt` (`Survivors.write` over the part's results) and no `mutation.html` or break check. `Shard.takes` reads the id as a hex number and compares its remainder modulo N with K - 1. The shard is in the options of `saved.jsonl`'s first line, so a part is continued only as the same part.

### Merged reports

`haxelib run hxmutate merge FILE... --out DIR` (`runner/Merge.hx`) reads report files by their `files`, and builds one report with `Report.build`: each file's source once (a different source for one file name is a Failure naming the file and the two reports), each mutant once by its id with the first status of `Builds.rank`'s order that any report gives it (a tie keeps the first report's `statusReason` and `duration`), `coveredBy` and `killedBy` as the union of all, `testFiles` as the union. Each mutant carries `functionName` (extra field, set by `Runner` from the manifest) so `merge` can write `survivors.txt` from the reports alone: function lines from it, test classes of a `Survived` line from `coveredBy`, and the `#if` conditions from `onlyWhen` (`{file, fn, mutant}`, each only what the level above doesn't have; `Conditions.hx` reads them from the source's `#if` lines for a survivor and sets them in `Runner`). Mutants are in the order of file, position, then id, whatever the order of the files given. `projectRoot` is the first report's. Relative paths are of the folder `merge` is run in, where `hxmutate.json` is looked for. The summary counts `no coverage` when a mutant is `NoCoverage` or has `coveredBy`.

## Saved results and coverage

- **Results (0.5.0, built):** `.hxmutate/saved.jsonl` (`runner/Saved.hx`), written as each mutant finishes, so a run that ends any way (Ctrl-C, a closed terminal, a crash, the power) leaves it. It is in the working folder, which a finished run removes whole; a failed run, `--list` and `--only` remove everything else and leave it.

  ```
  {"saved":1,"version":"0.5.0","config":"SHA-1 of hxmutate.json","options":"{\"mutate\":null,\"tests\":null,\"only\":null}","files":[{"file":"src/Calc.hx","hash":"3dff..."}]}
  {"id":"b35f972822f6","status":"Killed","duration":812.5,"killedBy":["CalcTest.testAdult"]}
  ```

  - The first line says what the run was: hxmutate's version, the hash of `hxmutate.json` as it is on disk, the options that choose mutants or tests (`--mutate`, `--tests`, `--only`, as JSON), and the manifest's `files` (every source file the test build compiled, with its hash). `--concurrency` is not in it: the report doesn't depend on it.
  - Each other line is one mutant that was tested: `id`, `status`, and `statusReason`, `duration`, `killedBy` when it has them. A kill that was confirmed under load also has `confirmedBy`, the test that failed: its class is still to run again on every worker at once (`Load.classRounds`), and a run that is continued does that, and checks the mutant alone if the test fails there. The line saved after a check alone has no `confirmedBy`. Each line is appended and the file closed, so a write that didn't finish is a last line with no line break, and it is dropped. A mutant with a status that needs no test run (`CompileError`, `NoCoverage`, `Ignored`) has no line: the run works those out again. A later line for the same id replaces an earlier one, so a verdict that is checked again can be saved again.
  - The next run, once it has built, compares the first line with its own: version, `hxmutate.json`, options, then each file. If all are the same and there are results, it prints `hxmutate: continuing: N of M mutants already have results` (N counts the mutants with a status that needs no test run too, as the stopped line does) and tests only the mutants with no line. Else, or with `--fresh`, it replaces the file with its own first line; when there were results it says `hxmutate: starting over: WHY` (`src/Calc.hx changed since the stopped run`, `hxmutate.json changed ...`, `the options on the command line changed ...`, `hxmutate's version changed ...`, `FILE is in the test build now, and wasn't in the stopped run`, `FILE is not in the test build now, and was in the stopped run`).
  - Results are saved by id as they finish, in any order; the report is in the manifest's order whatever the order of the lines.
- **Kept results (incremental, built):** `.hxmutate/incremental.json` (`runner/Incremental.hx`), written when an `--incremental` run finishes, and kept when the working folder is removed. `{"incremental":1,"version":"…","results":{ID:{"key":SHA1,"status":…,"statusReason":…,"duration":…,"killedBy":…}}}`, one result for every mutant (`BUILD` and a tab before the id with several builds). The `key` is the SHA-1 of the context (hxmutate's version and `hxmutate.json` less `concurrency`, `reportDir` and `incremental`), the `tests` patterns of the build, the id, the SHA-1 of the lines of the mutant's function (the file when the manifest has none), and what the tests are: `none` when no test reaches it, `ignored` or `excluded`, else the names of the tests that reach it with each class's file hash (and those of the classes they depend on), or `all` and the hash of every test class's file (with no per-test coverage, of the compiled files that no mutant is in). A run reuses the result when the key is the same. A run with `--mutate` keeps the results of the other files; one without `--incremental` leaves the file as it is.
- **Coverage (0.3.0, built):** with `HXMUTATE_COVERAGE=FILE`, the runtime appends to FILE and flushes after each line. A test framework's adapter calls `hxmutate.rt.Coverage.testStart(NAME)` and `testEnd()` around each test method (`NAME` is the test's name, such as `math.Vector2Test.testAdd`); `Active.is(n)` marks `n` while the file is open. The file is lines of tab-separated fields, marks being build indices separated by spaces:

  ```
  outside	14
  test	math.Vector2Test.testAdd	0.0123	3 9 14
  ```

  - `test NAME SECONDS MARKS`: written by `testEnd`: the indices marked since `testStart`, each once, and the seconds between the two calls (from `Sys.time()`). A test still running when the next starts is ended by it. A tab or line break in a name becomes a space.
  - `outside INDEX`: written the first time an index is marked while no test runs (a static initialiser, `setupClass`, between two tests), so that marks after the last test are not lost.
  - `runner/CoverageFile.read(path)` gives `{outside:Array<Int>, tests:Array<{name, seconds, marks:Array<Int>}>}`: indices sorted, each once, tests in the order they ended (a name that ends twice has two entries), and null when there is no file. A last line with no line break (a crash) is left out. `runner/Reach.reached(mutants, data)` turns the indices into the ids of the reached mutants through the manifest's `index`.
  - The runner sets the variable for the baseline only. A baseline with no file is an error: the tests didn't run the mutated build.
  - Tests that start threads are fine: marking never grows an array the threads share (Neko throws `$ablit` when two threads do). Each index of the build's table (`hxmutate_ids`) has a fixed slot in arrays made when recording starts, and a mark writes the same value to the same slot, from any number of threads. The order of marks in a line is the order of their first marks; for two threads marking at once it is either.

## The test framework's adapter (built)

utest is the one framework hxmutate knows. `UtestHook.install()` (an init macro the plan starts with `--macro hxmutate.UtestHook.install()`) builds `utest.Runner` with one call added to the end of its constructor, `rt/UtestAdapter.attach(this)`: the project's tests, runner and hxml are not changed. When `Runner` has what the adapter touches (its fixture tables, `onStart`, `onTestStart`, `onTestComplete`), the build macro writes the word `utest` into `.hxmutate/framework` (beside the settings file); no file, no known framework, and `perTest` works as `"all"`.

A test is `pack.Class.method`. The adapter:

- calls `rt/Coverage.testStart(name)` when a test starts and `testEnd()` when it completes;
- with `HXMUTATE_TESTS=FILE`, when the run starts takes out the tests the patterns of FILE don't pick, a class with none whole (its `setupClass` doesn't run), and keeps the classes a kept class depends on (`@:depends`) with all their tests. The patterns are `rt/TestPick`'s: a name with `*` for any characters, so `math.Vector2Test.*` is a class and `math.Vector2Test.testAdd` a method; read in order, a `!` pattern takes tests out again;
- with `HXMUTATE_RESULTS=FILE`, appends tab-separated lines: `start<TAB>NAME` as each test begins (the baseline names the last one when it runs too long), `test<TAB>NAME<TAB>pass<TAB>SECONDS` or `fail` as each test completes (it fails when an assertation is not a success; the seconds are from its `start` line to this one), and `depends<TAB>CLASS<TAB>DEPENDENCY...` for each class with dependencies when the run starts.

The runner (`runner/Selection.hx`) sets `HXMUTATE_RESULTS` for the baseline, which gives it the dependencies, and for each selected run, whose file says whether any test ran: a run that was given tests and finished none is no verdict, and the mutant is run again with every test (a confirming run, `Load.confirm`, that ended in the middle of its first test did run one). A mutant's tests are the test classes that reach it (`testSelection` `"class"`, writing `pack.Class.*` lines) or the methods (`"method"`), and the classes they depend on; reached only outside tests, it runs every test, or is `Ignored` with `ignoreStatic`. The time limit of a selected run is `(time to start + the baseline times of the tests it runs) × timeoutFactor + timeoutMS`, where the time to start is the baseline's time less all its tests'.

Each test has a limit too, whatever `coverageAnalysis` is: its seconds in the baseline's results file × `timeoutFactor` + `timeoutMS`, scaled as the run's limit is (`Selection.eachTest`). While a mutant runs, `runner/TestClock.hx` follows the run's results file, four times a second, and the run is stopped when the last test to start has run longer than that. The time counts from when hxmutate sees the `start` line, so a test never gets less than its limit.

## The runtime

Everything under `src/hxmutate/rt/` is compiled into the user's tests and runs before their statics exist, on every target. It uses `Sys`, files, arrays and strings, and nothing else: no `haxe.Timer` (Lime replaces it with something that needs its native library), no `EReg`, no `Map` of the project's types, nothing from the project. `rt/Env.hx` holds constants only.

The environment, files, the clock and the exit status go through `rt/Host.hx` and `rt/Appender.hx`: `Sys` and files on the `sys` targets, and on JS Node's `process` and `fs`, reached with `js.Syntax`, so a JS build needs no `hxnodejs`. They stand in for `Sys` and files, and still use nothing of the project's libraries.

In a browser (a Lime `html5` build, or a `-js` hxml with `page`; `runner/BrowserRun.hx`) there is neither, so the page asks hxmutate's own server, through `js.Syntax` and synchronous `XMLHttpRequest`: the mutant's id is in the page's address (`index.html?hxmutate=ID`, empty for the baseline, `none` for the load round); `GET /hxmutate/env?name=NAME` answers for `HXMUTATE_COVERAGE`, `HXMUTATE_TESTS`, `HXMUTATE_RESULTS` and `HXMUTATE_WORKER` (404 when unset, and for any other name); `GET /hxmutate/read?path=PATH` serves the file of test patterns and no other; `POST /hxmutate/append?path=PATH` appends to the results file or the coverage file of that run and no other; `POST /hxmutate/end?code=N` says the run ended (the adapter's `onComplete`, or `Host.exit`), and `POST /hxmutate/error` an uncaught error (the server puts a script that sends it at the top of the page it serves). Nothing counts after the end. A page opened without `hxmutate` in its address finds none of this: `Host.available()` is false.

## The hxml (built)

`runner/Hxml.hx` reads the project's hxml (and the hxml files it includes) once, in `Plan.make`. A line is `OPTION VALUE`; `#` lines and blank lines are skipped. A `--next`, `--each`, `--connect` or a target other than `-neko`, `-js`, `--interp`, `--run` stops the run as `FILE:LINE: ...`. With `-neko FILE` or `-js FILE` the build is kept: `.hxmutate/build.hxml` (the hxml without its `--cmd` lines) is built by the type-check loop, so the last passing pass is the build; a test run is then the `--cmd` lines in order (`Plan.runTests`), or `neko FILE` (`node FILE` for `-js`, `runner/Js.hx`; it stops the run when `node` isn't on the PATH), or the `run` command of `hxmutate.json`.

`page` in `hxmutate.json` (`Config.parsePage`; in each build with `builds`) makes a `-js` build a browser one: `Plan.checkPage` needs a `-js` line, no `--cmd` line and the `-js` file inside the page's folder, and `Plan.make` then makes the test run `Browser.command` for the page (relative to `dir`) in place of `node FILE`; `Js.needNode` isn't asked. `page` with `lime` or `run`, or an absolute page or one with `..`, fails in `Config.parse`. All of these are a Failure, exit status 2.


## Lime (built)

`lime` in `hxmutate.json` (`Config.LimeSettings`: `target`, `args`, `project`) takes the place of `hxml`; `Plan.make` then asks `runner/Lime.hx` for the two commands and the rest of the run doesn't know the difference.

- **The build** is `haxelib run lime build [PROJECT] TARGET ARGS... --app-path=.hxmutate/build --source=HXMUTATE/src "--haxeflag=--macro hxmutate.Mutator.apply()" "--haxeflag=--macro hxmutate.UtestHook.install()" -Dhxmutate_settings=FILE`, run in `dir`. It is also the type-check: the ladder in `Build` runs it again until it passes, and the last pass is the build. `--app-path` is what moves Lime's output folder (it overrides `<app path>`), so the project's own `bin/` is not touched. The project file is not edited.
- **A test run** is the file `haxelib run lime display [PROJECT] TARGET ARGS... --app-path=... --output-file` prints (asked once, in `Plan.make`), started in its own folder: `Command.cwd`, which `Exec.run` takes as its fourth argument. With `run` in `hxmutate.json`, that command is started in the same folder in its place.
- **Targets**: `Config.limeTargets`, now `neko`.
