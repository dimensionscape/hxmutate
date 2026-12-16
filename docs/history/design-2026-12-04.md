# hxmutate: design for Lime and OpenFL

This is a design, not intent: builders don't build it (`phasor code-ignore` marks it). It says where v0.1 falls short on Lime and OpenFL, what to release and in what order, which builder builds each item and what that costs, and how to tell that it works. The intent that builders do build is in the files it names; none of it is adopted yet.

Written 2026-12-04 by the design session (Fable 5.2), from v0.1 as landed, the threads open on that day, and measurements on the Lime checkout at `C:\mph\gx\lime` (8.4.0 in development, Haxe 4.3.7, Neko 2.4.1, Windows, 32 logical processors, with an unrelated hxcpp build running beside it).

## 1. Where v0.1 stands

v0.1 puts every mutant into one build and switches one on with `HXMUTATE_ACTIVE`. That part is right and stays. Three things keep it from Lime:

1. **It compiles for every mutant.** A run is `haxe test.hxml`, which only works when the hxml itself runs the tests with `--interp`, and compiles again each time.
2. **It runs every test for every mutant**, reached or not.
3. **It breaks on real code.** On Lime it crashed before the first mutant, and with the crash patched it would have stopped at the first compile error it couldn't place. The review and dogfood sessions found more of the same kind (section 3).

## 2. What was measured

Everything here ran in a scratch folder against copies; nothing in the Lime checkout or the haxelib folders was changed. The prototypes (a coverage-recording `Active`, a utest hook, the retry simulation) are in the shared notes folder for the builders.

### Lime's tools tests: `tests/tools/test.hxml`, a plain hxml that builds for Neko

300 utest tests of `src/lime/tools`, run as `neko bin/tools-tests.n`. Mutating `src/lime/tools/**` with v0.1's four mutators:

| | |
| --- | --- |
| Mutants | 3,219, in the 29 files the tests compile (`mutate` matches 50) |
| Type-check without and with the mutants | 2.6 s and 4.7 s; every mutant types on the first pass |
| Neko build without and with the mutants | 3.4 s and 6.8 s |
| One run of the tests, without and with the mutants compiled in | 4.7 to 6.0 s both ways: the switch costs nothing measurable |
| Start-up alone (no test selected) | 0.14 s |
| Mutants no test reaches | 1,557 (48%) |
| Tests that reach a reached mutant | median 13, mean 42, of 300 |

What a full run of those 3,219 mutants costs, one after another:

| Way of running | Time |
| --- | --- |
| v0.1 (compile and run all tests per mutant), if it could run a Neko hxml | about 9 h |
| Compile once, all tests per mutant | 4.8 h |
| Compile once, skip unreached mutants | 2.5 h |
| Compile once, the test classes that reach each mutant | 64 min |
| Compile once, the test methods that reach each mutant | 36 min |
| The last, on 16 workers | about 3 min |

### Lime's unit tests: `tests/unit/project.xml`, built by the Lime tools

128 test classes, 2,123 test methods, utest; CI runs them with `lime test neko`, `hl` and the hxcpp target of each system.

| | |
| --- | --- |
| `lime display neko` (gives the whole hxml) | 1.0 s, writes nothing |
| Type-check of that hxml without and with the mutants of `src/lime/**` | 5.6 s and 8.4 s |
| Mutants in `src/lime/**` | 15,980 made, at 11,361 distinct places (see the bugs below) |
| `lime build neko -release` without mutants, and with those of `math` and `utils` (2,027) | 13.6 s and 18.9 s |
| The built application with one test class selected (16 tests) | 0.47 s, start-up included |
| `math` tests alone (238 tests) | 1.2 s of tests; they reach 597 mutants, median 3 tests per mutant |
| Mutants of `math` and `utils` reached only before the first test | 29 of 1,246 reached |
| Compile errors that Haxe reports away from the mutant | 4 in all of Lime, one per compiler pass |

The flags hxmutate needs go through the Lime tools untouched: `lime build neko --source=<hxmutate>/src "--haxeflag=--macro hxmutate.Mutator.apply()" -Dhxmutate_settings=<file>` put all three into the generated hxml, and `lime display neko --output-file` named the program to run. No edit to `project.xml`.

**The whole unit suite did not finish on this machine**: it hangs at its 66th test (`utils.AssetCacheTest`), probably because the checkout's `lime.ndll` is older than its source. So the suite's full running time is not measured, and the gate of release 0.4.0 needs a machine where `lime test neko` passes.

**hxcpp was not measured.** The tools tests don't type on hxcpp, the unit tests didn't run to the end, and another hxcpp build was using the machine. The design doesn't need the number to choose an order; release 1.1 starts by measuring it.

### OpenFL (9.5.2, read but not run)

32 test groups in `tests/<group>/`, each a small program of its own with a `project.xml` and an hxp build script, utest throughout: 233 test classes, 1,444 test methods, 142,617 lines of source. CI runs them on Neko from generated hxml (`haxelib run hxp test -Dtarget=neko`) and through the Lime tools on Neko, HashLink and AIR. So OpenFL is many small test builds over one source tree, which is what `builds.md` is for. None of it was built or run: the worktree these facts were read from (`C:\mph\gx\openfl-worktrees\e4x-xml`) was removed from the machine during the session, before the one planned try.

### Per-target code

`#if` and `#elseif` lines in `src/lime`: 3,063, in 360 of 536 files. By what they name: `lime_cffi` 1,164 (all native targets share it), `js` 282, `html5` 269, `hl` 160, `cpp` 120, `neko` 91. OpenFL: `flash` 507, `js` 296, `html5` 262, `sys` 98, `cpp` 45. A Neko build reaches the native back end and the shared code; what it can't reach is mostly the HTML5 back end, not hxcpp-only or HashLink-only code.

## 3. Bugs found

Sixteen bug threads are open on `hxmutate.md`: three from this session's runs on Lime, eleven from the review session, two from the dogfood run on emitter. Section 7 has each one with the item that fixes it, its builder, and whether the fix waits for the owner to adopt the edited intent. All sixteen are fixed in the first published release.

## 4. Architecture

### One run

```
hxmutate.json ─► plan ─► build once ─► baseline ─► schedule ─► run mutants ─► report
                           │   ▲          │            │            │
                    type errors │      coverage     earlier       results,
                    leave mutants out  per test     results       as they finish
```

1. **Plan.** Read `hxmutate.json`. From the hxml, or from the Lime tools, work out two commands: the one that builds and the one that runs the tests once.
2. **Build once.** The mutator puts every mutant into the build and writes the manifest (every mutant: id, place, function, replacement). If Haxe reports errors, mutants are left out and the build is tried again.
3. **Baseline.** Run the tests with no mutant active. It must pass. It also records which mutants are reached, by which tests.
4. **Schedule.** For each mutant: `NoCoverage`, a reused result, or a run with a set of tests.
5. **Run.** Workers run the test command with `HXMUTATE_ACTIVE` set, one process per mutant, each with a timeout; results are saved as they finish.
6. **Report.** The JSON schema, the HTML page, the summary, the exit status.

Steps 2, 3 and 5 are the ones v0.1 has; what changes is that step 2 happens once, step 3 records, and step 5 runs less.

### The parts

| Part | Does | Runs where |
| --- | --- | --- |
| Runner | steps 1, 4, 5, 6; starts every process | Neko (`run.n`), as now |
| Mutator | puts mutants into the build; writes the manifest | inside the Haxe compiler, as init and build macros |
| Runtime | the switch; records what is reached; talks to the test framework | inside the test program, on its target |

They meet in files, never in memory: the settings file (runner to mutator), the manifest (mutator to runner), the coverage and results files (runtime to runner), and three environment variables (runner to runtime). Keeping those formats written down is what lets the parts be built in separate lanes.

### The mutator

It stays a build macro on untyped code, so it still can't know types: thread 97e1c76c3fec settled that, and check-and-retry stays. Five things change.

**A place is mutated once.** A mutant is a place in the source: file, start, end, mutator, replacement. The guard at that place is compiled wherever the code ends up (an inlined call, a `@:generic` copy, a class a `@:genericBuild` macro defines), and every copy tests the same number. v0.1 gave each copy its own.

**Only code in its own place is mutated.** An expression is a candidate only when its position is in a file `mutate` matches, in the same file as the field it is compiled in, and inside that field's own range. Three comparisons remove the code of `macro { … }` blocks and fields a macro added, which is everything Lime showed. One case is left: a macro that writes code and gives it the user's position (`@:pos`). For that, release 1.0 adds a second test (`precision.md`): the text of the file at the mutant's range, parsed and printed, must be the expression. Positions are byte offsets: slice bytes, not characters.

**Guards don't copy code.** v0.1 writes `is(n) ? (a || b) : (a && b)`, with `a` and `b` twice; nested, that is 2ⁿ. Each mutator gets a form with every operand once:

- `a == b` and `a != b`: `(a == b) != is(n)`.
- `!x`: `(!x) != is(n)`. Not `x == is(n)`: on targets that start a Bool at null, `null == false` is false where `!null` is true.
- `a && b`: `{ var t = a; (is(n) ? !t : t) ? b : t == true; }`. `a || b`: the same with `t` and `!t` swapped. Both keep short-circuiting, and the source's own test of `t` is kept, so a null `t` behaves as it does without hxmutate.
- a condition: `is(n) ? true : is(m) ? false : cond`, which already has `cond` once.
- `a < b` and the other three: `is(n) ? a <= b : is(m) ? a >= b : a < b` copies the operands three times, which is safe while operands of an ordering comparison hold no mutants worth the cost; with ArithmeticOperator they do, and then both operands go into temporaries first (`var l = a; var r = b;`), except literals. The temporaries keep each operand's own type.

**Ids come from the source, numbers from the build.** The id (12 hex digits, in `hxmutate.md`) names a mutant everywhere a person or a file sees it. Inside the build each place has a small integer, so the switch is one comparison and the coverage record is one array. The manifest maps one to the other. On hxcpp the integers must not move when unrelated code changes, or every C++ file changes and hxcpp's object cache is worth nothing: the runner keeps a table from id to integer in `.hxmutate/` and gives new mutants new integers (release 1.1).

**It tells the runner more.** For every mutant the manifest has its function (type, field, file, first and last line), so an error can be traced to the mutants of a function or a file; and it lists every source file the build compiled, with a hash, for continuing and incremental runs.

Two traps the builders should know:

- The macro runs for the macro context too when a macro uses a mutated class. Mutants belong to the test build only.
- hxmutate's `@:build` runs before a class's own build macro, so that macro sees rewritten bodies (thread 09d985508bd4). Try to run last; where that can't be had, the type-check ladder below catches what breaks.

### Type safety: a ladder

Thread 97e1c76c3fec decided check-and-retry by position. It needs more rungs, because Haxe often reports a mutant's error somewhere else: at the use of a variable the mutant left unassigned (4 places in Lime), at the end of a function that can now fall through, at a null-safety check, inside a macro.

1. Error at a mutant's own position: leave out that mutant.
2. Error inside a function that has mutants: leave out that function's mutants.
3. Error that names no such function, but whose message or call trace names a file with mutants: leave out that file's mutants.
4. Anything else: build once with no mutants. If that fails, it is the project's error: exit 2. If it passes, a mutant did it and the compiler won't say which: the first release stops and says so; release 1.0 halves the set of files with mutants until the build types, and leaves out the file that breaks it (`precision.md`).

Every rung ends in a build that types or a proof that the project itself doesn't. Typing errors come all in one pass (five errors in five functions were reported together); the "used without being initialized" kind comes one per pass, 8 seconds each on all of Lime. Two rules in the mutators keep those rare: a condition or right operand that assigns a variable isn't mutated, and neither is the `true` of `while (true)`. Those two rules cover all four places found in Lime, so with today's four mutators the ladder should have nothing to do there.

For a compiled target the build that types is the build: there is no separate `--no-output` pass. Haxe stops before writing anything when typing fails, so a failed attempt costs typing time only.

Rung 2 gives up every mutant of a function for one bad one. `precision.md` adds narrowing (find the culprits, put the rest back), which matters for code under `@:nullSafety`; Lime and OpenFL have none.

### The runtime

One small class, compiled into the test program, that must work on every target and before the program's own code is ready.

**It may depend on nothing.** It runs during other classes' static initialisation. The prototype used `haxe.Timer.stamp()` and crashed the Lime application at start-up: Lime replaces `haxe.Timer`, whose replacement needs Lime's native library, which wasn't loaded yet when `lime.math.RGBA` built its tables. The rule for builders: `Sys.getEnv`, `Sys.time`, a file handle, arrays and strings; no `haxe.Timer`, no `EReg`, no `Map` of the project's types, nothing from the project.

**The switch.** `is(n)`: load once (read `HXMUTATE_ACTIVE`, look the id up in the table the build embeds), then compare integers. On Neko the cost didn't show in a 5-second test run with 3,219 guards.

**Coverage.** With `HXMUTATE_COVERAGE=<file>`, `is(n)` also marks `n` in an array. At the end of each test the framework adapter writes the marked numbers as one line and clears the array; marks made outside any test go to a line of their own. The file is appended and flushed per test, so a crash loses one test at most. The same binary serves the baseline and every mutant: recording is a variable, not a different build.

**The utest adapter.** A build macro on `utest.Runner` adds one call at the end of its constructor. That call registers `onTestStart` and `onTestComplete` handlers (names, pass or fail, times, the coverage lines) and, when `HXMUTATE_TESTS` names a file of selected tests, sets the runner's `globalPattern` before any `addCase` runs. The prototype did exactly this on Lime's tools tests and on the Lime unit-test application, with no change to either. utest 1.13.2 is what Lime and OpenFL use; the adapter needs `Runner`'s constructor, its two dispatchers and `globalPattern`, and falls back to `"all"` when it can't find them.

Verdicts still come from the exit status, as in v0.1: the adapter's file says which test failed and which tests ran, not whether the mutant lived. One guard: a run that was given tests and reports none ran is never a verdict (utest exits 1 with "No tests executed", which would read as a kill).

### Test selection

Per mutant, the test classes that reach it (default), or the methods. Classes are the default because utest tests often share what `setupClass` made, and a test run without its neighbours can fail for reasons that aren't the mutant; on the tools tests the price is 64 minutes against 36. Mutants reached only outside tests run everything, or are `Ignored`: on Lime's `app` and `ui` packages there may be many, so hxmutate says how many before it starts.

### Running mutants

One process per mutant. The alternative, switching mutants inside one process, would save 0.14 to 0.3 seconds a mutant and lose the isolation that makes a hang, a crash or a corrupted static a clean verdict.

**Workers.** A pool of threads in the runner, each starting processes. Environment variables are per process and inherited at start, so a worker takes a lock, sets `HXMUTATE_ACTIVE` and the rest, starts the process, and releases it.

**Load.** Sixteen copies of a test program make each slower and can fail tests that watch the clock. So: one round of the unmutated tests on all workers at once sets the timeouts and names the tests that can't stand it, and a `Timeout`, or a kill by such a test, is run again alone before it is reported. That costs one test run per worker at the start and a short tail at the end.

**Process trees.** Windows: `taskkill /PID n /T /F`. Elsewhere: start the test under `setsid` where there is one and signal the group, else walk parent ids from `ps`. Both are commands, since Neko has no call for it. A sweep by executable path (processes whose program is under the build's output folder) catches orphans of the test program itself.

**Saving.** One JSON line per finished mutant, appended to a file in `.hxmutate/` and flushed. A stopped run and an incremental run read the same file; they differ only in how strict the reuse is (everything identical, or the rules of `incremental.md`).

### Builds: hxml, Lime, several

A build is a pair of commands and a folder. The hxml route derives them by reading the hxml (target, output file, `--cmd` lines) and writing a copy without the `--cmd` lines into `.hxmutate/`. The Lime route runs `lime build` with the extra arguments above and `--app-path` pointing into `.hxmutate/build/`, and asks `lime display --output-file` what to run.

With `builds`, each build has its own manifest, baseline and coverage; the ids are shared because they come from the source. A mutant's tests are the union over builds, and its status is the best any build gives. This is how per-target code is handled: a place under `#if cpp` is in the hxcpp build's manifest only, and the report still has one line for it. It is also how OpenFL's 32 test groups become one report.

## 5. Releases

The goal is hxmutate on haxelib, at a version good enough to improve Lime's and OpenFL's tests with. So the plan is a list of releases, each one adoptable on its own and each one usable for more than the last. Build cost is a constraint on every choice: the first release is the least that gives real use, and every item goes to the cheapest builder that should get it right the first time.

| Release | Intent to adopt | After it, on Lime and OpenFL |
| --- | --- | --- |
| **0.2.0**, the first one published | `hxmutate.md` (edited), `release.md` | Lime's tools tests, a file at a time: `ConfigData.hx`, 176 mutants, about 16 minutes. Any library with a Neko or `--interp` test hxml |
| 0.3.0 | `coverage.md`, `reading.md` | All of `src/lime/tools` in about an hour. The report says which code no test reaches, which test class to strengthen, and a survivor can be re-tested alone after a test is written |
| 0.4.0 | `lime.md` | Lime's unit tests and one OpenFL test group at a time, from their `project.xml`, a package at a time (`math`: about 4 minutes) |
| 0.5.0 | `workers.md` | Whole packages in minutes; a run can be stopped and carried on; a `Timeout` can be trusted |
| 0.6.0 | `builds.md`, `mutators.md` | All of OpenFL's 32 groups, or Lime's tools and unit tests, in one report; six more mutators |
| **1.0.0** | `precision.md` | See "What 1.0 means" |
| 1.1 | `targets.md` | hxcpp and HashLink builds of the same tests |
| 1.2 | `incremental.md` | Re-test only what a change touched; split a run over CI machines |

**0.1.0 should not go to haxelib.** A haxelib version can't be withdrawn, and 0.1.0 gives 0 mutants or a failed build on the commonest library layout (the dogfood run on emitter), passes a threshold with nothing tested, and can't run a compiled test build. It stays as a tag in the record.

**Why 0.2.0 stops where it does.** Everything in it is either needed to run at all on real code (the hxml's own folder, a compiled build, the crash, macro copies, errors away from the mutant) or is a silent wrong answer a published tool can't have (`--next`, `--connect`, nothing mutated). Coverage is left out although it halves the time: without it the tool is slow, not wrong, and a file at a time is how tests get improved anyway. Three things were moved out of 0.2.0 to keep it lean: the check of source text against generated code, the search for a file when the compiler names none, and narrowing. All three are in `precision.md`.

### What 1.0 means

1.0 is the release the owner can leave running on Lime and OpenFL and act on without checking its answers. That is five conditions, not a feature list:

1. **It runs their suites whole**: Lime's tools and unit tests, and all of OpenFL's groups, from their own project files, on Neko, in one report, in a time that fits a night on one machine.
2. **Its answers agree with the slow way**: per-test selection against every test, 16 workers against 1, continued against unbroken, on samples from both libraries. No known case of a wrong `Killed` or `Survived`.
3. **The report is something to work from**: unreached code apart from weak tests, the tests to strengthen named, one mutant re-testable, equivalent mutants recordable.
4. **What users depend on is fixed**: the fields of `hxmutate.json`, the options, the environment variables, how ids are made, and the report's format change only with a major version from here on.
5. **It is checked on Windows, Linux and macOS** by CI, and the README's set-ups for Lime and OpenFL were run with the release.

**After 1.0**: hxcpp and HashLink (1.1), incremental runs and runs in parts (1.2), then JS and the browser (the HTML5 back end, the largest body of code Neko can't reach), test frameworks other than utest, a report dashboard, and a home for the runner when Neko stops shipping with Haxe.

Leaving hxcpp out of 1.0 is a choice for the owner (section 10). The case for it: a Neko build already compiles the native back end and all shared code (`#if` lines that name `cpp` are 120 of 3,063 in Lime), so for finding weak tests hxcpp adds little, and it is the most expensive item in the whole plan.

## 6. Builders and cost

### How items are sized

Cost is counted in points: size × tier × effort.

- **Tier**, from the list prices of 3 November 2026 (input and output per million tokens: Haiku 5.5 $0.10 and $0.50, Sonnet 5.5 $2 and $10, Opus 5.5 $4 and $20, Fable 5.2 $8 and $40): Haiku 0.05, Sonnet 1, Opus 2, Fable 4.
- **Effort**: low 0.5, medium 1, high 2. These three numbers are an assumption about how many more tokens a builder spends, not a measurement.
- **Size**: S 1, M 3, L 8.

One point is a small item built by Sonnet at medium effort. The points say where the money goes, not how much it is: price the first landed item from its session's real usage and scale.

Two things follow from the prices. **Haiku is twenty times cheaper than Sonnet**, so every item that can be written as a table, an example and a golden file goes to Haiku, and a failed Haiku attempt costs less than deciding whether to risk one. **Opus is only twice Sonnet**, so Opus at medium effort costs what Sonnet costs at high: where an item needs judgement, Opus at medium is the same money and the better bet. Fable is assigned nowhere: no item needs more than Opus, and the design's open questions are the owner's, not a model's.

### What makes the cheap builders safe

- **A pattern to copy.** One file and one fixture folder per mutator; one check per area, whose `inputs` name only that area.
- **`--list` as the test harness.** A mutator's fixture is a source file and the list it should give. The check is one type-check and a text comparison: two seconds, no test run, and a wrong mutant is a diff.
- **Verdicts checked against each other.** Every faster way of running has a fixture that runs the slow way too and compares statuses. A selection bug fails a check instead of reporting `Survived`.
- **Formats written down once** (settings, manifest, coverage, results, environment), so lanes meet at files and never at each other's code.
- **Fixtures that already exist.** The review session left a fixture for each of its threads in the shared notes folder (`review-opus-fixtures`); the ladder's builder starts from them.
- **Three rules for the owner to add** once the restructure has landed (`phasor remember rules/…`), so every later builder gets them with its load:
  - `rules/layout`: one module per mutator in `src/hxmutate/mutators/`, one fixture folder per mutator, and a check for each area whose `inputs` name only that area.
  - `rules/runtime`: code under `src/hxmutate/rt/` is compiled into the user's tests and runs before their statics exist: it uses `Sys`, files, arrays and strings, and nothing else.
  - `rules/outside`: a builder never writes in a project hxmutate is tried on (Lime, OpenFL): copy the tests to a scratch folder, or build with the output folder set elsewhere.

### Release 0.2.0: 57 points

| | Item | Intent sections | Builder | Size | Points |
| --- | --- | --- | --- | --- | --- |
| D0 | The crash on an empty `default:`, now, on v0.1 as it is | none (a bug under adopted intent) | Haiku, medium | S | 0.05 |
| A0 | Restructure, no behaviour change: modules, a fixture folder per mutator, a check per area, the formats noted | none | Sonnet, high | L | 16 |
| A1 | The hxml's folder, settings, working files, nothing to mutate, progress | Running, Configuration, Working files, Exit status, Progress | Sonnet, medium | M | 3 |
| A2 | Read the hxml; build once for Neko; refuse what can't work | Targets | Sonnet, high | M | 6 |
| A3 | `--list`, `--mutate` | Command line | Haiku, high | S | 0.1 |
| B1 | Places, ids and guards | One mutant per place, Only code in its own place, Files outside the build, Ids, Build size | Sonnet, high | L | 16 |
| C1 | The type-check ladder | Type safety | Sonnet, high | M | 6 |
| D1 | The mutators' new exceptions | Mutators, LogicalOperator, ConditionalExpression, BooleanLiteral | Haiku, high | M | 0.3 |
| D2 | Start `haxe.cmd` on Windows | The compiler | Haiku, high | S | 0.1 |
| D3 | A limit on the baseline | Baseline | Haiku, medium | S | 0.05 |
| D4 | Sections whose wording now states a decision: `no-change` landings | EqualityOperator, What is mutated (interpolation), Outcomes, Report, Suppression | Haiku, low | S | 0.03 |
| E1 | `--version`, the package and its check, the changelog | `release.md`: Version, The package, No dependencies, The changelog | Haiku, high | M | 0.3 |
| E2 | CI on the GitHub mirror (section 9) | none | Haiku, high | S | 0.1 |
| E3 | The README and its two set-ups | `release.md`: What it runs on, The guides | Sonnet, medium | M | 3 |
| G | Gate: run it on Lime's tools tests and read the result (section 8) | none | Opus, medium | M | 6 |

Lanes, after A0 has landed: **A** (A1, then A2, then A3), **B** (B1), **C** (C1) and **D** (D1 to D4, E1, E2) share no module and run at once. E3 and G come last.

Why these tiers: A0 is all of the code and none of it new, and the checks say at once if behaviour moved. B1 and C1 are Sonnet at high effort and not Opus because their rules are now written as comparisons and rungs with a fixture each, and each has a loud acceptance test: `--list` on Lime gives 11,361 lines with no id twice, and every review fixture ends in a report instead of exit 2. If B1 misses that test twice, give it to Opus at medium: the same points. G is Opus because reading twenty mutants against Lime's source and saying whether the tool told the truth is the one judgement here nobody can write down.

### Release 0.3.0: 30 points

| | Item | Intent sections | Builder | Size | Points |
| --- | --- | --- | --- | --- | --- |
| F1 | Record what is reached; `NoCoverage`; the two scores | `coverage.md`: Coverage analysis, Reached, NoCoverage | Sonnet, high | M | 6 |
| F2 | The utest adapter and selection | Tests, Test selection, A run that tests nothing, Code that runs outside tests | Sonnet, high | L | 16 |
| F3 | `tests` patterns; stop at the first failure | Choosing tests, First failure | Sonnet, medium | S | 1 |
| F4 | Tests in the report | Tests in the report | Haiku, high | S | 0.1 |
| F5 | The survivors list, `--only`, `ignore` | `reading.md`, all three sections | Haiku, high | M | 0.3 |
| F6 | The README's guide from a survivor to a test | none | Sonnet, medium | S | 1 |
| G | Gate: 200 mutants of Lime's tools, selected against all tests | none | Opus, medium | M | 6 |

F1 and F2 start together and meet at the coverage file. F2 is the riskiest item in the plan, because its mistakes are silent in both directions, and it is still Sonnet: the prototype in the shared notes already does it on Lime, the intent has an example for each rule, and its check runs every fixture both ways and compares.

### Releases 0.4.0 to 1.0.0

| Release | Item | Intent | Builder | Size | Points |
| --- | --- | --- | --- | --- | --- |
| 0.4.0 | Build and run through the Lime tools | `lime.md`, all | Sonnet, high | M | 6 |
| | README set-ups: Lime's unit tests, one OpenFL group | none | Sonnet, low | S | 0.5 |
| | Gate, on a machine where Lime's unit tests pass | none | Opus, medium | S | 2 |
| | | | | | **8.5** |
| 0.5.0 | Stop whole process trees; Ctrl-C | `workers.md`: No process left behind, Stopping | Sonnet, high | M | 6 |
| | The pool of workers | Workers, Telling workers apart | Sonnet, high | M | 6 |
| | Load: the round, and verdicts checked alone (after the pool) | Tests under load, Verdicts checked alone | Sonnet, high | M | 6 |
| | Save and continue | Continuing a stopped run | Sonnet, medium | M | 3 |
| | macOS added to CI | none | Haiku, medium | S | 0.05 |
| | Gate: the same report from 1 and 16 workers, and after a kill | none | Sonnet, medium | S | 1 |
| | | | | | **22** |
| 0.6.0 | Several builds, one report | `builds.md`, all | Opus, medium | L | 16 |
| | ArithmeticOperator, UnaryOperator, UpdateOperator, AssignmentOperator: one lane each | `mutators.md` | Haiku, high | S × 4 | 0.4 |
| | `mutator.excludedMutations` | Choosing mutators | Haiku, medium | S | 0.05 |
| | StringLiteral | StringLiteral | Sonnet, medium | S | 1 |
| | BlockStatement | BlockStatement | Sonnet, high | M | 6 |
| | Gate: OpenFL's groups in one report | none | Opus, medium | S | 2 |
| | | | | | **25.5** |
| 1.0.0 | The source-text check | `precision.md`: Only code the source holds | Opus, high | M | 12 |
| | Find the file | Finding the file | Sonnet, medium | S | 1 |
| | Narrowing | Narrowing a compile error | Sonnet, high | M | 6 |
| | Review everything a user depends on, before it is fixed | none | Opus, medium | S | 2 |
| | Documentation complete | none | Sonnet, medium | M | 3 |
| | Gate: Lime and OpenFL whole (section 8) | none | Opus, high | M | 12 |
| | | | | | **36** |

Several builds is Opus because it changes what a run is, across planning, scheduling and the report at once, with no pattern to copy. The source-text check is Opus at high effort because what a macro does to positions can't be listed in advance. Everything else has a pattern or a check.

The six mutators need only 0.2.0 and touch nothing else: they can be built whenever a Haiku lane is free and ship in whichever release is next.

### Where the money goes

| Release | Points | Share |
| --- | --- | --- |
| 0.2.0 | 57 | 32% |
| 0.3.0 | 30 | 17% |
| 0.4.0 | 8.5 | 5% |
| 0.5.0 | 22 | 12% |
| 0.6.0 | 25.5 | 14% |
| 1.0.0 | 36 | 20% |
| **To 1.0** | **179** | |
| 1.1 (hxcpp 32, the rest 8) | 40 | |
| 1.2 | 6 | |

By tier, to 1.0: Sonnet 119 points, Opus 58, Haiku under 2, for 16 of the 46 items. The two largest single costs are the restructure and B1, 16 each, both in the first release: that is what real code asks for. Of Opus's 58, 28 are gates, which are runs and readings on Lime and OpenFL; skipping a gate is the one saving here that isn't one.

## 7. The 16 open bug threads

Every one is fixed in release 0.2.0. "Intent" says whether the fix waits for the owner to adopt the edited `hxmutate.md`: where it doesn't, the adopted text already asks for the behaviour and a builder can land the fix now, citing the thread.

| Thread | From | What | Item | Builder | Intent |
| --- | --- | --- | --- | --- | --- |
| 9453d29db9c2 | design | Crash on a `switch` with an empty `default:` | D0 | Haiku, medium | no |
| d22578aa9c6a | dogfood | An hxml that only works from its own folder | A1 | Sonnet, medium | **yes**: `dir` (Running, Configuration) |
| 2a8869256d59 | dogfood | A run with no mutants exits 0 and passes a threshold | A1 | Sonnet, medium | **yes**: Exit status |
| f6fb34ecf53b | review | Working folder left behind after exit 2 | A1 | Sonnet, medium | **yes**: Working files |
| 4640caef5961 | review | `--next`: every mutant silently `Survived` | A2 | Sonnet, high | **yes**: Targets |
| 7ad5c149bcb9 | review | `--connect`: mutants never switched on | A2 | Sonnet, high | **yes**: Targets |
| 9eecd10d09bb | design | Code a macro copies or writes is mutated once per copy | B1 | Sonnet, high | **yes**: One mutant per place; Only code in its own place |
| ebc7eb7ba34e | review | Build time doubles with each term of an `\|\|` chain | B1 | Sonnet, high | **yes**: Build size |
| 9e9acac357bd | design | An error reported away from the mutant stops the run | C1, and D1 for the conditions that assign | Sonnet, high | **yes**: Type safety; LogicalOperator; ConditionalExpression |
| 1b4d5e12ba1d | review | `while (true)` with a return inside: "Missing return" | C1, and D1 for the loop's `true` | Sonnet, high | **yes**: Type safety; BooleanLiteral |
| ecfa5e707497 | review | `@:nullSafety` stops the run | C1 | Sonnet, high | **yes**: Type safety |
| 09d985508bd4 | review | A macro fails on a mutated argument | C1 | Sonnet, high | **yes**: Type safety |
| b74d46a823fb | review | `message.reporting=pretty` hides mutant errors | C1 | Sonnet, high | no |
| acfaeaf4c612 | review | Mutants equal to the original; the same change twice | D1 | Haiku, high | **yes**: Mutators; ConditionalExpression |
| 86d03e1be39a | review | `haxe.cmd` can't be started on Windows | D2 | Haiku, high | **yes**: The compiler |
| e52bfc0d5812 | review | String interpolation isn't mutated | D4 | Haiku, low | **yes**: What is mutated now lists it as an exception; no code |

Grouped so lanes don't collide: three threads in the run's set-up (A1), two in the hxml reader (A2), two in the walk and the guard (B1), five in the type-check loop (C1), and the mutators' own rules (D1). 9e9acac357bd and 1b4d5e12ba1d each have two halves in different modules: the ladder makes the run survive, and a rule in the mutator stops the bad mutant being made. Either half alone closes the thread's symptom; both are wanted.

Four type-safety threads say the adopted text is already broken ("must never stop the other mutants"), so C1 could land before adoption. It shouldn't: which mutants are given up, and what their `statusReason` says, is new intent.

## 8. Using it: what Lime, OpenFL and their tests need

Use is someone reading a report and writing a better test. That needs a suite that can be mutation-tested, a report that says what to do, and a short loop from a survivor to a test that kills it.

### The loop

1. Pick a file. `haxelib run hxmutate --mutate src/lime/tools/ConfigData.hx`.
2. Open `reports/survivors.txt` (0.3.0), or the HTML page. Each line is one of three things:
   - **`NoCoverage`**: no test runs this code. Write one.
   - **`Survived`**, with the test classes that reach it: a test runs this code and doesn't check what it does. Add the assertion there.
   - **A mutant no test could kill.** Record it in `ignore` with the reason, and it stops coming back.
3. Write the test. `haxelib run hxmutate --only ID` says in seconds whether it kills the mutant.
4. Run the file again; go to the next.

The list is plain text on purpose: an agent writing tests reads it as easily as a person, and `--only` gives it a yes or no.

### What each suite needs, and where that belongs

| Need | Where | Release |
| --- | --- | --- |
| **Lime's tools tests** (`tests/tools`): nothing. A plain Neko hxml, 300 tests in 5 seconds, no native library, no window | hxmutate (`dir`), and a set-up in the README | 0.2.0 |
| **Lime's unit tests**: built from `project.xml`, so they need the Lime route | hxmutate | 0.4.0 |
| The unit application opens a window, plays sound and binds ports even to test `math`. Not a change to Lime: `tests` patterns keep a run to one package's tests, and start-up is 0.3 seconds | hxmutate (`tests`) | 0.3.0 |
| A unit suite that passes on the machine. Here it hangs at `utils.AssetCacheTest`; `lime.ndll` is probably older than the source | Lime's own set-up (rebuild the native library); a line in the README | owner |
| The Lime checkout's haxelib folder can't resolve Lime (it asks for StageWebView 1.1.0; 1.0.1 is installed) | this machine | owner |
| **OpenFL's groups**: each has a `project.xml`, so the Lime route runs one, and `builds` runs all 32 in one report. Their hxp build scripts are not read, and needn't change | hxmutate | 0.4.0, 0.6.0 |
| OpenFL's test time and flakiness | **not measured**: the OpenFL worktree was removed from this machine during the session | first gate that touches OpenFL |
| Tests that fail when 16 copies run, or only pass after another test | found by hxmutate (the round under load; the comparison of selected against all), **fixed upstream**. This is part of what "improving the test harness" will turn out to mean | 0.3.0, 0.5.0 |
| Mutants no test can kill | hxmutate (`ignore`), not `@:noMutate` in Lime's source | 0.3.0 |
| `hxmutate.json`, and `.hxmutate/` and `reports/` in `.gitignore` | upstream, if the owner wants them tracked: two small files per repository | owner |
| A nightly job in Lime's and OpenFL's CI | upstream, and not before 0.5.0 on Linux: it needs a virtual display (`run` with `xvfb-run`) and process groups | after 0.5.0 |

Nothing has to change in Lime or OpenFL before hxmutate can be used on them. What goes upstream comes out of using it: new tests, tests made independent, and optionally the configuration.

## 9. Release engineering

**Versions.** `0.x.0` for each release above, `0.x.y` for fixes between them, both from `haxelib.json`. A haxelib version is permanent, so a version is submitted only after its gate. Each release is a `phasor tag`; `phasor release-notes` between two tags is the source of the `CHANGELOG.md` section, of `releasenote` in `haxelib.json` and of the GitHub release's text.

**The package.** The release-prep session's `tools/Pack.hx` already builds `run.n` fresh and zips it with `src/`, `haxelib.json`, `README.md` and `LICENSE`, and refuses a zip that would carry tests or fixtures. To add (item E1): `CHANGELOG.md`; a check that installs the zip into an empty haxelib folder and runs a fixture through `haxelib run hxmutate`, which is the only test of what a user actually gets; and `--version`. Two fields of `haxelib.json` are empty and only the owner can fill them: `url`, and `contributors`, which must hold the haxelib account that submits.

**CI: yes, from 0.2.0.** hxmutate's promises are about other machines (paths, line endings, process control, a `haxe` that is a script), and its builders work on one Windows machine. A workflow on the GitHub mirror, in the code so the export carries it:

- on every push: Windows and Linux, Haxe 4.3.7, every check, then pack and the install-from-zip check; macOS joins at 0.5.0, when process control lands;
- weekly: one file of Lime's tools tests at a pinned Lime commit (it needs only hxp, format and utest from haxelib), with `--list` compared to a saved list and a short run. This is the cheapest standing proof that hxmutate still works on Lime.

The mirror's `main` is written only by `phasor export`; a red run becomes a thread, raised by whoever watches the mirror. The repository is private today, which limits free CI minutes and leaves `url` pointing nowhere a user can read: making it public at 0.2.0 solves both, and is the owner's call.

**Submitting, each release.** The first six steps are a builder's; the seventh is the owner's.

1. The release's intent is resolved, every check passes, the gate's threads are concluded.
2. `version` and `releasenote` in `haxelib.json`, the `CHANGELOG.md` section, the versions in the README.
3. `phasor tag v0.2.0`.
4. `haxe tools/pack.hxml` writes `dist/hxmutate-0.2.0.zip`.
5. The install-from-zip check passes on that zip.
6. `phasor export --sign`, and push the mirror with its tag.
7. **The owner**: `haxelib submit dist/hxmutate-0.2.0.zip`, with their own account. Before the first one, `haxelib search hxmutate` to see that the name is free.
8. From a clean machine or the CI: `haxelib install hxmutate`, then `haxelib run hxmutate --version`.

## 10. Choices, and what was turned down

| Chosen | Turned down | Why |
| --- | --- | --- |
| First published release is 0.2.0 | Publishing 0.1.0 | It fails on common layouts and can't be withdrawn |
| 0.2.0 without coverage | Coverage in the first release | Slow is acceptable for a file at a time; wrong isn't. It keeps the first release to what real code demands |
| The Lime route before workers | Workers first | Lime's unit tests and all of OpenFL are unreachable without it; with coverage a package runs in minutes on one worker |
| 1.0 on Neko alone; hxcpp at 1.1 | hxcpp in 1.0 | Neko compiles nearly all the code hxcpp does; hxcpp is the costliest item (32 points of 40) |
| Neko first, then hxcpp, HashLink, JS | hxcpp first | Lime's and OpenFL's tests already run on Neko; a Neko build with 3,219 mutants takes 7 seconds; the runner is Neko |
| Keep mutants in one build, switched at run time | Compile per mutant | Minutes of C++ per mutant, thousands of mutants |
| Keep the build macro | Rewriting source files into a shadow class path | A parser for all of Haxe with `#if`, and no knowledge of what the build compiles |
| Keep check-and-retry, with a ladder | Typing each mutant alone; typed-tree mutation | Settled in thread 97e1c76c3fec; measured at 4 extra passes on all of Lime |
| Position rules in 0.2.0, the text check at 1.0 | The text check first | Three comparisons remove everything Lime showed; the rest needs Opus |
| One process per mutant | Many mutants in one process | Start-up is 0.14 to 0.3 s; isolation is what makes a hang a `Timeout` and not a lost run |
| The mutant guards are the coverage probes | A coverage library | Nothing more to compile in, and exactly the granularity needed |
| Class-level selection by default | Method-level | Tests of one class share set-up; 64 minutes against 36 buys not chasing false kills. Method-level is a setting |
| Verdict by exit status | Verdict from the framework's results | Works with any framework and matches what CI would say |
| Check suspect verdicts alone | Lower the worker count until nothing flakes | Keeps the speed and puts the cost on the few mutants that need it |
| A stopped run continues only if nothing changed | Always reuse by rule | Two promises of different strength shouldn't share a default |
| Ids from source text | Numbers by position | Stable across machines, line endings, targets and edits elsewhere; `ignore`, `--only` and merged reports all rest on it |
| `dir` in the config, config at the root files are named from | A `root` field pointing up | One idea that also serves `builds` |
| Build Lime projects into `.hxmutate/build/` | Build in place | A mutated `bin/` that the user later runs or ships is a trap |
| `ignore` in `hxmutate.json` | Only `@:noMutate` in source | Lime's and OpenFL's source shouldn't carry a tool's marks |
| No Fable builder | Fable for the gates | Opus reads a report against source well enough at half the price; nothing here needs more |

## 11. Risks

| Risk | What it would look like | What holds it |
| --- | --- | --- |
| A cheap builder gets an item subtly wrong | A check passes and the tool lies | Golden lists, verdicts compared both ways, and a gate on real code before each release. Escalate one tier after two misses, not before |
| Selection misses a test | A mutant reported `Survived` that the whole suite kills | The 0.3.0 gate compares 200 mutants both ways; `"coverageAnalysis": "all"` is always there |
| Tests depend on each other | False kills when a class runs alone | Class-level default, `@:depends` followed; the same gate finds the rest |
| The utest adapter breaks on another utest | No per-test data | It checks for what it needs and falls back to `"all"`, saying so |
| Tests that open windows, play sound or bind ports, sixteen at once | Failures under load | The round under load, verdicts checked alone, `HXMUTATE_WORKER`, `concurrency` |
| Mutants reached only at start-up are many in Lime's `app`, `ui` and native back end | Each runs every test: hours | hxmutate counts them before starting; `ignoreStatic`; `tests` |
| Lime's unit suite doesn't pass on the machine at hand | No baseline | Seen here. `dryRunTimeoutMinutes` stops the wait; `tests` runs the part that passes |
| A macro gives its code the user's position | A mutant in code nobody wrote | Rare; fixed at 1.0 (`precision.md`); visible in the report as a mutant whose text doesn't match |
| An error the ladder can't place | Exit 2 on a project that compiles, saying a mutant did it | Honest in 0.2.0, fixed at 1.0; a fixture per review thread |
| Many one-per-pass errors once BlockStatement exists | Dozens of 8-second passes | Its static rule; narrowing |
| OpenFL was not run at all | Surprises at the 0.4.0 gate | Its groups are small utest programs like Lime's tools tests; the gate is where it is found out |
| Orphans on Windows that `taskkill /T` can't see | Stray processes after a timeout | Sweep by executable path |
| Non-ASCII source before a mutant | Positions off, mutants missing | Byte offsets, a fixture with an accented comment |
| The haxelib name is taken, or the account isn't in `contributors` | The submit fails | Checked before 0.2.0's last step |
| Neko stops shipping with Haxe | The runner needs a new home | The runner uses only `sys` and threads |

## 12. Gates

A gate is a run on real code and a reading of the result, before a release is submitted. It writes threads, not code. Never in the checkouts themselves: copy the test folder to a scratch folder and point class paths at the checkout.

| Release | The gate |
| --- | --- |
| 0.2.0 | On Lime's tools tests: `--list` for `src/lime/tools/**` has one line per place and no id twice (3,219 today). A run on `ConfigData.hx` finishes. Ten survivors and ten kills are read against the source and the tests: for a kill, make the change by hand and watch the test fail. Every fixture gives the same statuses under `--interp` and under Neko. The package installs from its zip and runs |
| 0.3.0 | 200 mutants of `src/lime/tools` picked at random get the same status with `"perTest"` as with `"off"`. Each difference is a selection bug or a test that depends on another, and is run down. The survivors list for one file is worked through by hand, to see that it is enough to write tests from |
| 0.4.0 | Where Lime's unit tests pass: `src/lime/math/**` against the unit build. One OpenFL group against its package. `bin/` untouched afterwards |
| 0.5.0 | The same report from 1 and 16 workers, twice; killed half way and run again, the same report; no test process alive afterwards |
| 0.6.0 | Lime's tools and unit builds in one report; OpenFL's groups in one report; the count of mutants reached only at start-up, and what they cost |
| 1.0.0 | All of `src/lime` and all of OpenFL, overnight. Time per phase recorded. A sample of 200 across both, selected against all tests. The README's set-ups run as written |

## 13. Questions for the owner

1. **Is 0.2.0 the first version on haxelib**, with 0.1.0 never submitted?
2. **Is 1.0 without hxcpp acceptable?** The plan puts hxcpp and HashLink at 1.1. If hxcpp must be in 1.0, it adds about 40 points, a fifth more.
3. **Target order after Neko.** Proposed in thread 1ed2fefc9e02: hxcpp, HashLink, JS.
4. **For the first submit**: the haxelib account name for `contributors`, the `url`, and whether the GitHub repository becomes public at 0.2.0.
5. **Where the configuration lives.** May `hxmutate.json`, and `.hxmutate/` in `.gitignore`, go into Lime's and OpenFL's repositories, or do they stay untracked?
6. **StringLiteral**: off unless asked for (proposed, thread dacdab4459a0), or on unless excluded?
7. **A passing Lime unit suite.** It hangs here. The 0.4.0 gate needs a checkout and `lime.ndll` on which `lime test neko` passes, and an OpenFL checkout to stay put.
8. **Linux.** CI on Linux is planned from 0.2.0 for hxmutate itself. Will Lime's and OpenFL's own mutation runs be on Linux too? That decides how early `xvfb` and process groups are tested.
9. **utest only, for now?** Anything else gets whole-run coverage.
