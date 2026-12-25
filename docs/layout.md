# Layout

Where things are, which check covers which area, and which files each item of the 0.2.0 plan touches (`design.md`, section 6). Written by item A0, which moved the code without changing what it does. Read `formats.md` for what the parts pass to each other.

## Source

```
src/hxmutate/
  Run.hx                  the haxelib entry: finds the project folder, parses options, runs
  Failure.hx Glob.hx Paths.hx     small shared helpers (also used inside the compiler)
  Mutator.hx              the build macro: walks the code, says where mutants go
  UtestHook.hx            the build macro that attaches the utest adapter to utest.Runner
  Guard.hx                writes a guard into the code; numbers the mutants; embeds the id table
  Manifest.hx             the manifest: typed, written by Guard, read by Build
  MutatorSettings.hx      the settings file: typed, written by Build, read by Mutator
  mutators/               what each mutator changes: one module per mutator
    Mutators.hx           the list of mutators and what they share (Site, print, allows)
    EqualityOperator.hx LogicalOperator.hx ConditionalExpression.hx BooleanLiteral.hx
  rt/                     compiled into the user's tests (read "The runtime" in formats.md)
    Active.hx             the switch: `Active.is(n)`
    Coverage.hx           records which mutants the tests reach: `testStart`, `testEnd`, `mark`
    Env.hx                the names the runner and the runtime agree on
    Host.hx Appender.hx   the environment, files, clock and exit: `Sys` and files, or Node's `process` and `fs` on JS
    TestPick.hx           which test names a list of patterns picks (`*`, `!`)
    UtestAdapter.hx       around each test: coverage, the tests to run, the results file
  runner/                 runs in Neko (`run.n`): one run, step by step
    Runner.hx             puts the steps in order; the exit status; the report files
    Cli.hx                the command line's options: `--mutate`, `--list`, and the errors for the rest
    Config.hx             hxmutate.json
    Plan.hx               the folders and the two commands (type-check, test run)
    Setup.hx              a project's own setup: the `prepare` command and the `env` variables (`projects.md`)
    Builds.hx             several builds in one report: the mutants of every build as one list, one status from many, a test's build in its name
    Hxml.hx               reads the hxml: the target, the --cmd lines, the copy that builds once
    Js.hx                 JS on Node: `node FILE` runs the build, and it must be on the PATH
    Browser.hx            JS in a browser: which browser (the `browser` setting, else Chrome or Edge), and the test run that opens a page in it
    BrowserRun.hx         one test run in a browser: a server on a free port of 127.0.0.1, the browser headless on a profile folder of its own, how the page said the run ended, the browser stopped with all it started
    Lime.hx               the Lime route: `lime build` with hxmutate's flags into .hxmutate/build, the program `lime display --output-file` names
    Build.hx              builds with every mutant; leaves out those that don't type-check
    CompilerErrors.hx     finds mutants in the compiler's errors
    Baseline.hx           the run with no mutant; its time; records coverage
    Program.hx            stops the run when the test program isn't the one hxmutate built any more, or no longer starts a test
    CoverageFile.hx       reads the coverage file
    Reach.hx              which mutants the baseline reached, through the manifest
    Mutants.hx            one test run per mutant: outcome, timeout, progress lines in the report's order
    Pool.hx               runs jobs on several workers at once (concurrency)
    Load.hx               tests under load (the unmutated tests on every worker at once, before any mutant, and the classes that killed, after them all) and the runs of verdicts that load could have caused, again, a quarter of the workers at a time, at the end
    Doubts.hx             with `perTest`: a mutant's run that sets a doubtful test aside and goes on with the others, and the check alone of the tests set aside (`time.md`)
    Saved.hx              saves each result as it finishes, and decides whether a stopped run can be continued
    Incremental.hx        keeps every result for the next run, and the key a result rests on (`incremental.md`)
    Cpu.hx                the logical processors, for concurrency's default
    Exec.hx               starts a process, with a timeout and its own environment; a stopped run takes its whole process tree
    Tree.hx               stops a process and everything it started (taskkill /T, setsid, ps), and the sweep by path
    Watchdog.hx           a second process that stops the test runs if hxmutate is stopped (Ctrl-C), and says how far it got
    Selection.hx          which tests each mutant runs, their time limit, the run that tests nothing
    TestClock.hx          the time limit for each test of a run, from the results file the tests write
    Report.hx             the JSON and HTML report, the summary, the score
    Shard.hx              --shard K/N: which mutants a part takes
    Merge.hx              `merge FILE... --out DIR`: report files as one report
    Survivors.hx          survivors.txt: the mutants to look at, with their test classes
```

`hxmutate.Mutator.apply()` and `hxmutate.rt.Active.is` are names that reach the user's build; they stay where they are.

## Tests and fixtures

One folder per area under `tests/`, the same under `fixtures/` where the area has fixture projects, and one hxml that runs the area alone:

```
tests/AREA.hxml           haxe tests/AREA.hxml  builds tests/AREA/Main.hx for Neko and runs it
tests/AREA/Cases.hx       the area's test classes: add a new one here, never to TestAll
tests/AREA/Test*.hx       the tests (package AREA)
tests/FixtureTest.hx      the base of tests that run hxmutate over a fixture: run("AREA/name"), report(...)
tests/TestAll.hx          the whole suite: every area's Cases (lanes don't edit it)
fixtures/AREA/NAME/       a project: hxmutate.json, test.hxml, src/, test/
test.hxml                 the whole suite: haxe test.hxml
```

A fixture is a small Haxe project that hxmutate is run over: `{"hxml": "test.hxml"}` and an hxml that builds with `--interp`. Its `reports/` and `out/` folders are output and are ignored by `.gitignore`.

### One fixture per mutator

`fixtures/mutators/NAME/` has a source file that gives mutants of that mutator only (no other mutator may find anything in it), a test, and `expected.txt`: one line per mutant, `FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT STATUS`, in the order of the report. `tests/mutators/TestMutators.hx` runs the fixture and compares. That is a `--list` line without its id and with the status, so **item A3 can add the comparison through `--list`**: one type-check and a text comparison, no test run. Until then the comparison runs the whole fixture.

To add a mutator: a module in `src/hxmutate/mutators/`, its name and rule in `Mutators.hx`, a call in `Mutator.walk` if it needs a new kind of expression, a fixture folder, a method in `TestMutators.hx`.

## The checks, one per area

A check in `.checks/` is a command and the files it depends on. Each area's check names only that area's files, so a change to one area runs one check. `tests.json` runs everything. Times are on the machine that built A0 (Windows, Haxe 4.3.7).

| Check | Command | Area (inputs) | Time |
| --- | --- | --- | --- |
| `util` | `haxe tests/util.hxml` | Glob, Paths, Failure | 2 s |
| `config` | `haxe tests/config.hxml` | `runner/Config.hx` | 1 s |
| `report` | `haxe tests/report.hxml` | `runner/Report.hx` | 1 s |
| `reading` | `haxe tests/reading.hxml` | `runner/Survivors.hx`, `fixtures/reading/` | 8 s |
| `exec` | `haxe tests/exec.hxml` | `runner/Exec.hx`, `Tree.hx`, `Watchdog.hx`, `Run.hx`, `fixtures/exec/`: also stopping whole process trees, and Ctrl-C (`TestStop`) | 15 s |
| `workers` | `haxe tests/workers.hxml` | `runner/Pool.hx`, `Load.hx`, `Doubts.hx`, `Cpu.hx`, `Mutants.hx`, `Exec.hx`, `Selection.hx`, `Saved.hx`, `fixtures/workers/`: the same run on 1 and 4 workers, `HXMUTATE_WORKER`, tests under load, kills confirmed, the classes that killed run again under load, verdicts checked alone, only the doubtful tests run again | 3 min |
| `saved` | `haxe tests/saved.hxml` | `runner/Saved.hx`, `Mutants.hx`, `Runner.hx`, `Cli.hx`, `fixtures/saved/`: a run stopped part-way and run again, a changed source, `--fresh` | 2 min |
| `configfile` | `haxe tests/configfile.hxml` | `runner/Config.hx`, `Saved.hx`, `Cli.hx`, `Runner.hx`, `Plan.hx`, `fixtures/configfile/`: `--config FILE`, a missing file, saved results kept apart per config file | 1 min |
| `rt` | `haxe tests/rt.hxml` | `rt/` | 1 s |
| `build` | `haxe tests/build.hxml` | `Build.hx`, `CompilerErrors.hx`, `fixtures/build/` | 4 s |
| `baseline` | `haxe tests/baseline.hxml` | `Baseline.hx`, `fixtures/baseline/` | 3 s |
| `runner` | `haxe tests/runner.hxml` | `Run.hx`, `Runner.hx`, `Plan.hx`, `Cli.hx`, `Mutants.hx`, `fixtures/runner/` | 8 s |
| `places` | `haxe tests/places.hxml` | `Mutator.hx`, `Guard.hx`, `Manifest.hx`, `MutatorSettings.hx`, `fixtures/places/` | 19 s |
| `mutators` | `haxe tests/mutators.hxml` | `mutators/`, `fixtures/mutators/` | 19 s |
| `lime` | `haxe tests/lime.hxml` | `runner/Lime.hx`, `fixtures/lime/`: the commands, and one fixture mutated through `lime` (needs Lime; `HXMUTATE_REQUIRE_LIME=1` makes a missing Lime a failure) | 35 s |
| `selection` | `haxe tests/selection.hxml` | `Selection.hx`, `UtestHook.hx`, `rt/`, `fixtures/selection/`: the utest adapter, test selection, and every fixture run both ways | 3 min |
| `coverage` | `haxe tests/coverage.hxml` | `rt/Coverage.hx`, `CoverageFile.hx`, `Reach.hx`, `Baseline.hx`, `fixtures/coverage/` | 33 s |
| `jsnode` | `haxe tests/jsnode.hxml` | `runner/Js.hx`, `Hxml.hx`, `rt/`, `fixtures/jsnode/`: a JS build run on Node (needs `node` on the PATH) with utest and without, the exit status, a hang stopped with what it started | 35 s |
| `browser` | `haxe tests/browser.hxml` | `runner/Browser.hx`, `BrowserRun.hx`, `rt/`, `fixtures/browser/`: `BrowserRun` on small pages (how a run ends, what the server answers, what is left behind), and `-js` builds with utest, an uncaught page error, a failing baseline and no framework, run in headless Chrome or Edge. Skips loudly where none is installed; `HXMUTATE_REQUIRE_BROWSER=1` makes that a failure | 75 s |
| `setup` | `haxe tests/setup.hxml` | `runner/Setup.hx`, `Baseline.hx`, `Cli.hx`, `Run.hx`, `Runner.hx`, `fixtures/setup/`: `prepare`, `env`, the no-test warning, `--help` | 25 s |
| `builds` | `haxe tests/builds.hxml` | `runner/Builds.hx`, `Config.hx`, `Plan.hx`, `Runner.hx`, `Saved.hx`, `Survivors.hx`, `TestFiles.hx`, `fixtures/builds/`: `builds` in `hxmutate.json`: two hxml builds over one source tree (a `#if` and a file only one build compiles), the report, `--list`, `--only`, `--tests` with a build's name, a stopped run continued, 4 workers | 2 min |
| `incremental` | `haxe tests/incremental.hxml` | `runner/Incremental.hx`, `Mutants.hx`, `Runner.hx`, `Cli.hx`, `Config.hx`, `Saved.hx`, `fixtures/incremental/`: a second run reuses what an edit left alone (a function, a test class, a callee), `--force`, the setting, a changed `hxmutate.json` | 2 min |
| `shard` | `haxe tests/shard.hxml` | `runner/Shard.hx`, `Cli.hx`, `Runner.hx`, `Saved.hx`, `fixtures/shard/`: `--shard K/N`, the parts together are every mutant once, a part's report | 15 s |
| `merge` | `haxe tests/merge.hxml` | `runner/Merge.hx`, `Report.hx`, `Builds.hx`, `Run.hx`, `fixtures/merge/`: `merge`, the first status that any file gives, the tests of all, sources that differ, `thresholds.break`, the parts of a real run merged to the whole run | 15 s |
| `pack` | `haxe tools/pack.hxml dist/check.zip` | `tools/`, `src/`, `run.hxml`, the package files | 1 s |
| `tests` | `haxe test.hxml` | everything | 35 s |

An area's check doesn't run when a file outside the area changes, so a change that reaches across areas runs `tests` too. The checks that run fixtures start the Haxe compiler several times per mutant; they take as long as that.

## Which item touches which files

| Item | Source | Tests, fixtures | Check |
| --- | --- | --- | --- |
| A1 dir, working files, nothing to mutate, progress | `runner/Config.hx` (`dir`), `Plan.hx`, `Runner.hx`, `Mutants.hx` | `tests/config`, `tests/runner`, `fixtures/runner/` | `config`, `runner` |
| A2 read the hxml, compiled build | `runner/Plan.hx`, `Config.hx` (`run`), `Runner.hx`, `Mutants.hx`, `Baseline.hx` calls the plan's commands | `tests/runner`, `fixtures/runner/` | `runner` |
| A3 `--list`, `--mutate` | `runner/Cli.hx`, `Runner.hx` | `tests/runner`; the `--list` comparison of `fixtures/mutators/*/expected.txt` | `runner`, `mutators` |
| B1 places, ids, guards | `Mutator.hx`, `Guard.hx`, `Manifest.hx`, `MutatorSettings.hx`, `rt/Active.hx`, `rt/Env.hx`; the id's type in `runner/Report.hx` is already a string | `tests/places`, `fixtures/places/` | `places`, `rt` |
| C1 the ladder | `runner/Build.hx`, `CompilerErrors.hx` | `tests/build`, `fixtures/build/` | `build` |
| D1 the mutators' exceptions | `mutators/*.hx`: the rules (`binary`, `condition`, `literal`, `negation`) | `tests/mutators`, `fixtures/mutators/` | `mutators` |
| D2 `haxe.cmd` | `runner/Exec.hx` | `tests/exec` | `exec` |
| D3 a limit on the baseline | `runner/Baseline.hx`, `Config.hx` (`dryRunTimeoutMinutes`) | `tests/baseline`, `fixtures/baseline/`, `tests/config` | `baseline`, `config` |
| D4 `no-change` landings | none | none | none |
| E1 `--version`, package, changelog | `Run.hx`, a new `Version.hx`, `tools/Pack.hx`, `haxelib.json`, `CHANGELOG.md`, `README.md` | `tests/` of its own | `pack`, a new check |
| E2 CI | `.github/` | none | none |

### Where two lanes share a file, and what keeps them apart

- **`runner/Config.hx`** is read by A1, A2 and D3. Its settings, field list and parsing are grouped (build and run, mutate, timing, result): A1 and A2 add to the first group, D3 to the third. Sync before adding a field.
- **`mutators/*.hx`** are D1's rules and B1's guard forms. Each rule function ends in one `Guard.make(...)` call on its own lines: B1 changes those calls (and `Guard.hx`), D1 changes what comes before them.
- **`Manifest.hx`** is B1's format and C1's input. C1 builds against the format in `formats.md` and hand-written manifests; it doesn't wait for B1's writer.
- **The id** is a string everywhere outside `Guard.finish` (`ManifestEntry.id`, `MutantResult.id`, `HXMUTATE_ACTIVE`). The progress line counts with the loop's index, not with the id. B1 changes how ids are made and `rt/Active.hx` reads them; nothing in `runner/` needs to change for that.
- **`Plan.hx`** is the only place that knows the compiler's command line. `Build`, `Baseline` and `Mutants` start `plan.typeCheck` and `plan.test`. For a compiled target A2 changes the plan, and `Build` runs the same loop on whatever the plan says to run.
- **`Run.hx`** is E1's (`--version`, which is answered before any option is parsed); **`Cli.hx`** is A3's. `Runner.run` already takes the parsed `options`, so A3 doesn't touch `Run.hx`.
- **Test classes** go in the area's `Cases.hx`; `TestAll.hx` and `tests/FixtureTest.hx` are not edited by lanes.

### Known overlaps A0 couldn't remove

- The line `hxmutate: N files match mutate but are not in the test build` (B1, "Files outside the build") and the error `nothing to mutate: mutate matches 0 files` (A1) both need the files `mutate` matches and the files the build compiled. B1 puts the compiled-file list in the manifest; whoever lands second reads it from `Manifest`.
- A1 and C1 both change what `Runner` does when a build fails (the working folder is left behind after exit 2; the ladder builds again with no mutants). C1 stays inside `Build.hx` and throws `Failure`; A1 cleans the folder in `Runner.hx` whatever is thrown.
