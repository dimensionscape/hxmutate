# hxmutate

hxmutate is a mutation testing tool for Haxe. It makes small deliberate changes ("mutants") to a project's source, runs the project's own tests against each one, and reports which changes the tests failed to notice. A surviving mutant points at code whose behaviour no test pins down.

This file is the core of hxmutate: how a run goes, the four mutators that are always type-safe, how mutants are compiled, switched and judged, and the report. Anything not described here is out of scope for now (see the last section).

## Running

hxmutate is a haxelib library. In a project's folder, `haxelib run hxmutate` reads `hxmutate.json` from that folder, builds the tests with every mutant in them, runs them once with no mutant active, then once per mutant, and writes the report.

The project's own `.hxml` is used as it is: the user doesn't edit it, add a library to it or keep a second copy of it for mutation testing.

The build and the tests run in the folder `dir` names (see Configuration), as `haxe test.hxml` typed in that folder would. File names in `mutate` and in the report are relative to the project folder, wherever `dir` is.

Example: a library with `src/Emitter.hx` and `test/test.hxml`, whose hxml says `-cp ../src` and so only works from `test/`, is tested from the library's folder with `{"dir": "test", "hxml": "test.hxml"}`. Its mutants are reported in `src/Emitter.hx`.

## Targets

How the hxml runs the tests decides how hxmutate does:

| The hxml has | The build | Each test run |
| --- | --- | --- |
| `--interp` or `--run` | none is kept: Haxe compiles and runs in one step | `haxe` with the hxml, so every run compiles again |
| `-neko FILE` or `--neko FILE` | once, by `haxe` with the hxml without its `--cmd` lines | the hxml's `--cmd` lines in order, or `neko FILE` when it has none |

`-cmd` is the same as `--cmd`. With `run` set in `hxmutate.json`, each test run is that command instead.

A compiled build is made once per run of hxmutate, however many mutants there are, and its time is no part of the baseline or of a timeout.

Example: `test.hxml` has `-neko bin/test.n` and `--cmd neko bin/test.n`, and the project has 300 mutants that all type-check. Haxe compiles once, and `neko bin/test.n` runs 301 times.

These are errors (see Exit status), and the message names the line of the hxml:

- any other target (`-cpp`, `-hl`, `-js` and the rest);
- `--next` or `--each`: the mutants would be in one section and the tests in another;
- `--connect`: a compilation server keeps typed code from an earlier build, without the mutants.

Undecided: which targets come after Neko, and in what order (hxcpp, HashLink, JS on Node). Thread 1ed2fefc9e02.

## The compiler

hxmutate runs the `haxe` that the same command line would run. On Windows that includes a `haxe.cmd` or `haxe.bat` on the `PATH`.

Example: with only lix's `haxe.cmd` on the `PATH` and no `haxe.exe`, `haxelib run hxmutate` runs as it does with `haxe.exe`.

## Configuration

`hxmutate.json` is a JSON object with these fields:

| Field | Required | Default | Meaning |
| --- | --- | --- | --- |
| `hxml` | yes | | The hxml that builds and runs the tests, relative to `dir` |
| `dir` | no | `.` | The folder the build and the tests run in, relative to the project folder |
| `run` | no | from the hxml | The command for one test run, as a list: the program, then its arguments. It runs in `dir` |
| `mutate` | no | `["src/**/*.hx"]` | Glob patterns for the source files to mutate, relative to the project folder |
| `timeoutMS` | no | `5000` | Added to the timeout, in milliseconds (see Outcomes) |
| `timeoutFactor` | no | `1.5` | Multiplies the baseline time in the timeout (see Outcomes) |
| `dryRunTimeoutMinutes` | no | `5` | The longest the baseline may take (see Baseline) |
| `thresholds.break` | no | none | The lowest acceptable mutation score, 0 to 100 (see Exit status) |
| `reportDir` | no | `reports` | Where the report files go, relative to the project folder |

A missing or unreadable `hxmutate.json`, a missing `hxml` field, or an unknown field is an error (see Exit status), and the message names the file and the field.

An unknown field named `exclude` is most likely meant to leave files out, so its message also says how: with a `!` pattern in `mutate`.

Example: `"exclude": ["src/ui/Scroller.hx"]` stops the run with `hxmutate: hxmutate.json: unknown field "exclude". To leave files out, start a pattern in mutate with !, such as "!src/ui/Scroller.hx"`.

A pattern in `mutate` that starts with `!` leaves out the files it matches. A file is mutated when it matches a pattern without `!` and none with it, whatever the order of the patterns. The same holds for `--mutate`. A pattern that matches no file, with or without `!`, is named in a warning, and the run goes on.

Example: `"mutate": ["src/**/*.hx", "!src/macros/**/*.hx"]` mutates every file under `src` but those under `src/macros`. With `"!src/Macro.hx"` and no such file, the run prints `hxmutate: warning: "!src/Macro.hx" in mutate matches no file`.

## Command line

`haxelib run hxmutate` takes these options:

- `--mutate PATTERN`, any number of times: for this run, these patterns replace `mutate` from `hxmutate.json`.
- `--list`: print one line per mutant, then the count, and exit with status 0. If nothing is left to mutate, it stops with the same error as a run (see Exit status). No test runs and no report is written. A mutant that doesn't type-check has ` CompileError` at the end of its line.

Each line of `--list` is `ID FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT`.

Example: in a project whose `src/Calc.hx` has `return age >= 18;` on line 5 and nothing else to mutate, `haxelib run hxmutate --list` prints:

```
b35f972822f6 src/Calc.hx:5:10 EqualityOperator age >= 18 -> age > 18
26dc4aea9409 src/Calc.hx:5:10 EqualityOperator age >= 18 -> age < 18
2 mutants in 1 file
```

An option hxmutate doesn't know is an error (see Exit status), and the message names it.

## Mutators

Only mutators whose every mutant type-checks whenever the original does are here. The report names each mutant's mutator. Source a pattern doesn't match is left alone.

No mutant is the same as the code it replaces, and no two mutants at one place make the same change.

### EqualityOperator

| Original | Mutants |
| --- | --- |
| `a == b` | `a != b` |
| `a != b` | `a == b` |
| `a < b` | `a <= b`, `a >= b` |
| `a <= b` | `a < b`, `a > b` |
| `a > b` | `a >= b`, `a <= b` |
| `a >= b` | `a > b`, `a < b` |

Example: `if (count >= limit)` gives two mutants, `if (count > limit)` and `if (count < limit)`.

When the operands are an abstract that overloads one comparison (`@:op(A < B)`) but not the one a mutant needs, that mutant is a `CompileError` (see Type safety; decided in thread d8c76cac8cbd).

### LogicalOperator

`a && b` becomes `a || b`, and `a || b` becomes `a && b`.

Example: `if (ready && visible)` gives one mutant, `if (ready || visible)`.

When `b` assigns a variable, the expression is left alone: the mutant would use the variable without assigning it.

Example: `while (jobs.length > 0 && (start = now()) < end)` gives no LogicalOperator mutant.

### ConditionalExpression

The condition of an `if`, a `while`, a `do … while` and a ternary `?:` is replaced, once by `true` and once by `false`. The condition of a `while` or `do … while` loop is replaced only by `false`, since `true` only makes a loop that never ends.

Example: `if (x > 0) a() else b();` gives two mutants, `if (true) a() else b();` and `if (false) a() else b();`.

Two kinds of condition are not replaced:

- one that is already the literal `true` or `false`: BooleanLiteral changes those;
- one that assigns a variable: the mutant would use the variable without assigning it.

Example: `while ((line = next()) != null) use(line);` gives no ConditionalExpression mutant. Its `!=` still gives the EqualityOperator mutant `==`.

### BooleanLiteral

`true` becomes `false`, `false` becomes `true`, and `!x` becomes `x`.

Example: `return !list.isEmpty();` gives one mutant, `return list.isEmpty();`.

The `true` of `while (true)` is left alone: with `false`, a function that returns from inside the loop no longer compiles.

Example: `if (true) x *= 2;` gives one mutant, `if (false) x *= 2;`, named BooleanLiteral. `while (true) { … }` gives none for its condition.

## What is mutated

Every expression in the files `mutate` matches is mutated, except:

- macro functions, and code inside `macro` expressions;
- code that a macro brings from somewhere else (see Only code in its own place);
- code that a `#if` excludes from the test build;
- code inside string interpolation (`'${a > b}'`);
- anything marked `@:noMutate` (see Suppression).

`inline` functions are mutated: the mutant goes wherever the function is inlined.

### One mutant per place

A place in the source gives its mutants once, however many times the build compiles it. An `inline` function, a `@:generic` class and a class that a macro copies for each type parameter all give one mutant per place, and switching it on changes every copy.

Example: `Event<T>` is built by `@:genericBuild` and used as `Event<Int->Void>` and as `Event<String->Void>`. An `if (a == b)` in `Event.hx` gives three mutants, not six, and each of them is active in both types.

### Only code in its own place

An expression is mutated only when its position is inside the field it is compiled in: in the same file as that field, between the field's start and its end. Code whose position is anywhere else was brought there by a macro, and has no mutant.

Example: a build macro in `src/macros/Build.hx` adds a `toString` method to `src/Item.hx`, made from `macro { return name == null ? "" : name; }`. The `==` and the `?:` have positions in `Build.hx` and are compiled in a field of `Item.hx`: no mutant is reported for them, in either file.

### Files outside the build

A file that `mutate` matches but the test build doesn't compile has no mutants. The summary says how many such files there are, and names up to ten of them, one to a line, with how many more there are.

Example: `mutate` matches 50 files and the tests import 29 of them. The run mutates the 29, and prints `hxmutate: 21 files match mutate but are not in the test build`, then ten of the files and `and 11 more`. With one such file it prints `hxmutate: 1 file matches mutate but is not in the test build: src/ui/DeviceUtil.hx`.

## Mutant switching

All mutants are compiled into one build. Each has an id, and the test build runs with at most one mutant active: the environment variable `HXMUTATE_ACTIVE` names it by its id. With the variable unset, empty or naming no mutant, the build behaves exactly as the unmutated source does.

Example: `return a == b;` with mutant `4f0c2d9a71be` on its `==` behaves as `return a != b;` when `HXMUTATE_ACTIVE=4f0c2d9a71be`, and as `return a == b;` with any other value or none.

Mutants are listed, run and reported in order of file path, then position in the file.

### Ids

An id is 12 hex digits: the start of the SHA-1 of six values joined by line feeds, as UTF-8:

1. the file, relative to the project folder, with `/` between folders;
2. the type and field the mutant is in, as `pack.Type.field`, with `new` for a constructor;
3. the mutator's name;
4. the original code, printed the way the replacement is;
5. the replacement;
6. how many mutants before it in that field have the same mutator, original and replacement: `0` for the first.

So the same source gives the same ids on every machine, operating system and target, and an edit to one function leaves the ids in every other function as they were.

Example: in `src/Calc.hx`, the function `Calc.isAdult` has `return age >= 18;`. Its mutant `age > 18` has the id `b35f972822f6`, the start of the SHA-1 of `src/Calc.hx`, `Calc.isAdult`, `EqualityOperator`, `age >= 18`, `age > 18` and `0`.

### Build size

Building with every mutant takes time in proportion to the size of the source: an expression's operands are compiled once, however many mutants are on it or around it.

Example: a function that returns a chain of 20 comparisons joined by `||` (`c == 0 || c == 1 || … || c == 19`) has 39 mutants, and its test build type-checks in under 5 seconds.

## Type safety

A mutant that does not type-check must never stop the other mutants from running. It is reported as `CompileError`, with the compiler's message as its `statusReason`, and counted as the report schema counts that status.

hxmutate builds with every mutant and reads the compiler's errors (decided in thread 97e1c76c3fec). Each mutant's code carries a position that names it, so:

- an error at a mutant leaves out that mutant;
- an error on a line that a mutant's code spans (an operand it kept, say) leaves out the mutants of the smallest such place; if the error is still there on the next try, the rules below take it;
- an error anywhere else leaves out every mutant of the function the error is in;
- an error in no function that has mutants leaves out every mutant of the first file with mutants that the error's lines name (a macro that fails on a mutated argument says where it was called from).

Then the build is tried again, until it type-checks. A mutant left out with its function or file has the compiler's message and where it was reported as its `statusReason`: `MESSAGE (at FILE:LINE)`.

The result is the same whatever error format the hxml asks for (`-D message.reporting=pretty`).

An error that names no file with mutants stops the run (see Exit status). hxmutate builds once more with no mutant at all, and the message says which it is: `the test build doesn't compile`, or `a mutant breaks the test build and the compiler doesn't say which`, each followed by the compiler's output.

Example: a class under `@:nullSafety` has

```haxe
public static function len(s:Null<String>):Int {
	if (s != null)
		return s.length;
	return 0;
}
```

Its three mutants (`s == null`, `true`, `false`) each stop `s.length` from compiling, and Haxe reports that at `s.length`, not at a mutant. All three are `CompileError` with `Null safety: Cannot access "length" of a nullable value. (at src/Name.hx:5)`, and the mutants in every other function run.

Example: `f.writeString(self + " " + pid);`, with ArithmeticOperator asked for, has the mutant `self + " " - pid`. Haxe reports `String should be Int` at `self + " "`, on that mutant's line and not at the mutant. That mutant alone is `CompileError`, and the other mutants of the function run.

## Baseline

Before any mutant, the tests run once with no mutant active. If they fail, hxmutate stops with an error (see Exit status) and says that the tests must pass before mutation testing. The time the baseline took is used in the timeout.

A baseline that takes longer than `dryRunTimeoutMinutes` is stopped, and that is an error too: the message names the setting. With a test framework hxmutate knows (see Tests in `coverage.md`), it also names the last test that started, so the user knows which test hung.

Example: with the default of 5 minutes, a test run that hangs is stopped after 5 minutes with `hxmutate: error: the tests ran for more than 5 minutes with no mutant active (dryRunTimeoutMinutes); the last test to start was app.FutureTest.testWaitForAll`.

## Outcomes

Each mutant ends with one status:

- `Killed`: the test run exited with a non-zero status.
- `Survived`: the test run exited with status 0.
- `Timeout`: the test run took longer than the limit, `baseline × timeoutFactor + timeoutMS`, and hxmutate stopped it; then hxmutate ran the mutant once more, with three times that limit, and stopped it again. A mutant whose second run ends in time gets `Killed` or `Survived` from that run's exit status, so a slow machine doesn't turn a survivor into a detected mutant.
- `CompileError`: the mutant does not type-check (see Type safety).

Example: with a baseline of 6 s and the default settings, the limit is 14 s. A mutant stopped at 14 s runs again with a limit of 42 s. If that run ends after 9 s with status 0, the mutant is `Survived`; if it is stopped at 42 s, it is `Timeout`.

The mutation score is the share of mutants detected, `Killed` plus `Timeout`, out of all mutants except `CompileError`, as a percentage with one decimal.

Example: 42 mutants, of which 35 are killed, 2 time out and 5 survive, score 88.1%.

## Progress

Before it builds, and before the baseline, hxmutate prints a line saying what it is starting, so that a build of several minutes isn't silence.

Example: `hxmutate: building the tests` and then `hxmutate: running the tests without mutants`. With `builds`, the first names the build: `hxmutate: building unit`.

After the baseline, hxmutate prints how many test runs it will make:

```
hxmutate: 3219 mutants to run
```

Once twice as many runs as there are workers have finished, it prints how long the rest will take at the pace of those runs. The estimate so counts what a run really does, such as running only the tests that reach its mutant, rather than the whole baseline. A run with fewer mutants than that gets no estimate.

Example: with 16 workers, after the 32nd run has finished, `hxmutate: about 4 min left, not counting timeouts`.

Then it prints one line as each mutant finishes: its place in the run, its status, mutator, file and line, and its replacement.

Example: `[17/3219] Killed EqualityOperator src/Calc.hx:5 age > 18`.

## Report

hxmutate writes `mutation.json` and `mutation.html` into `reportDir`, and prints a summary.

- `mutation.json` is valid against `mutation-testing-report-schema`, with `language` set to `haxe`. Every mutant has its id, its mutator name, its status, the replacement text and its location in the original source: file, line and column of its start and end.
- `mutation.html` shows the same report with `mutation-testing-elements`, so it opens in a browser with no server. It loads version 3.9.0 of that script from unpkg, so it needs a network connection to draw (decided in thread cfa2cbf6e8b0).

The summary, printed when the run ends:

```
hxmutate: 42 mutants, 35 killed, 2 timeout, 5 survived, 0 compile errors
mutation score: 88.1%
report: reports/mutation.html
```

## Suppression

`@:noMutate` keeps code from being mutated:

- on a class, no mutants in the class;
- on a field, no mutants in that field;
- on an expression, no mutants in that expression: `@:noMutate (a == b)`.

`@:noMutate("EqualityOperator", "LogicalOperator")` limits the suppression to the mutators it names. A name that isn't a mutator is a compile error that names it.

Example: with `@:noMutate("ConditionalExpression")` on a function containing `if (a && b)`, the `&&` is still mutated and the condition is not replaced.

## Working files

hxmutate keeps its working files in `.hxmutate/` in the project folder. It writes nothing else in the project but the report in `reportDir` and the output of the test build.

Whatever hxmutate puts in the system's temporary folder is gone when the run ends: when it finishes, when it stops with an error, and when it is stopped with Ctrl-C.

A run that stops with exit status 2 writes no report and doesn't create `reportDir`.

Example: after a run whose baseline fails, a project that had no `reports/` folder still has none.

## Exit status

- `0`: the run finished, and either no `thresholds.break` is set or the score is at or above it.
- `1`: the run finished, and the score is below `thresholds.break`. The message gives the score and the threshold.
- `2`: hxmutate could not run: a configuration error, a test build that doesn't compile, a failing baseline, or nothing to mutate. The message goes to stderr as `hxmutate: error: MESSAGE`.

A run with no mutants is an error, so that nothing tested never passes a threshold. The message says how many files `mutate` matched and how many of them the test build compiles.

Example: `mutate` is `["lib/**/*.hx"]` and the project has no `lib` folder: `hxmutate: error: nothing to mutate: mutate matches 0 files`, exit status 2.

## Out of scope for now

These are planned and should not be built yet:

- mutators that can produce mutants that don't type-check: `ArithmeticOperator`, `StringLiteral`, `BlockStatement`, `UnaryOperator`, `UpdateOperator`;
- running only the tests that reach each mutant (coverage analysis), and the `NoCoverage` status;
- testing several mutants at once, and continuing a run that was stopped;
- Lime and OpenFL project files (`project.xml`);
- targets other than `--interp` and Neko;
- incremental runs that re-test only changed code;
- uploading the report to a dashboard.
