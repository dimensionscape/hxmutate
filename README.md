# hxmutate

Mutation testing for Haxe. hxmutate makes small deliberate changes ("mutants") to your source, runs your own tests against each one, and reports which changes your tests failed to notice. A surviving mutant points at code whose behaviour no test pins down.

```
$ haxelib run hxmutate
hxmutate: 5 mutants to run, about 4 s
[1/5] Survived EqualityOperator src/Calc.hx:3 age > 18
[2/5] Killed EqualityOperator src/Calc.hx:3 age < 18
[3/5] Survived EqualityOperator src/Calc.hx:7 age > 18
[4/5] Killed EqualityOperator src/Calc.hx:7 age < 18
[5/5] Survived LogicalOperator src/Calc.hx:7 age >= 18 || citizen
hxmutate: 5 mutants, 2 killed, 0 timeout, 3 survived, 0 compile errors
mutation score: 40.0%
report: reports/mutation.html
```

You don't change your `.hxml`, add a library to it or keep a second copy of it: hxmutate uses the one you point it at, as it is.

## Requirements

- Haxe 4.3 and the Neko that comes with it, both on your `PATH`. The runner is a Neko program (`run.n`).
- Tests that build with one hxml and exit with a non-zero status when a test fails (utest does this). The hxml's target is `--interp`, or Neko (`-neko FILE`); see [Limits](#limits-of-020).
- Windows, Linux or macOS.

Tested with Haxe 4.3.7, Neko 2.4.1 and utest 1.13.2, on Windows and Linux. Other versions and systems are untested.

hxmutate depends on no other library. A project that doesn't use utest builds and runs with hxmutate as one that does: its tests only have to exit non-zero on failure.

## Install

```
haxelib install hxmutate
haxelib run hxmutate --version
```

The second command prints `hxmutate 0.2.0`. To install from a zip instead (see [Building from source](#building-from-source)):

```
haxelib install hxmutate-0.2.0.zip
```

## From nothing to a first report

You need a project with tests that pass. This one has `src/Calc.hx`:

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

and a utest case in `test/TestMain.hx` that checks a little of it:

```haxe
import utest.Assert;
import utest.Runner;
import utest.ui.Report;

class TestMain extends utest.Test {
	function testAdult() {
		Assert.isTrue(Calc.isAdult(30));
		Assert.isFalse(Calc.isAdult(5));
	}

	function testVote() {
		Assert.isTrue(Calc.canVote(30, true));
	}

	static function main() {
		var runner = new Runner();
		runner.addCase(new TestMain());
		Report.create(runner);
		runner.run();
	}
}
```

`test.hxml` builds and runs it on Haxe's interpreter:

```
-cp src
-cp test
-lib utest
-main TestMain
--interp
```

**1. Say how the tests run.** In the project's folder, next to `test.hxml`, create `hxmutate.json`:

```json
{ "hxml": "test.hxml" }
```

**2. See the mutants** without running any test:

```
$ haxelib run hxmutate --list
b35f972822f6 src/Calc.hx:3:10 EqualityOperator age >= 18 -> age > 18
26dc4aea9409 src/Calc.hx:3:10 EqualityOperator age >= 18 -> age < 18
712378c3d178 src/Calc.hx:7:10 EqualityOperator age >= 18 -> age > 18
24663b6b2035 src/Calc.hx:7:10 EqualityOperator age >= 18 -> age < 18
bbd7b4bcda2b src/Calc.hx:7:10 LogicalOperator age >= 18 && citizen -> age >= 18 || citizen
5 mutants in 1 file
```

Each line is `ID FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT`. The id is 12 hex digits and is the same on every machine for the same source.

**3. Run it:**

```
$ haxelib run hxmutate
hxmutate: 5 mutants to run, about 4 s
[1/5] Survived EqualityOperator src/Calc.hx:3 age > 18
[2/5] Killed EqualityOperator src/Calc.hx:3 age < 18
[3/5] Survived EqualityOperator src/Calc.hx:7 age > 18
[4/5] Killed EqualityOperator src/Calc.hx:7 age < 18
[5/5] Survived LogicalOperator src/Calc.hx:7 age >= 18 || citizen
hxmutate: 5 mutants, 2 killed, 0 timeout, 3 survived, 0 compile errors
mutation score: 40.0%
report: reports/mutation.html
```

hxmutate runs your tests once with no mutant active (the baseline), then once per mutant, then writes the report into `reports/` and prints a summary. Open `reports/mutation.html` in a browser (it needs a network connection; see [Report](#report)). You will probably want `reports/` and `.hxmutate/` in your `.gitignore`.

**4. Read it.** Three mutants survived. `age > 18` on `isAdult` survived because no test calls `isAdult(18)`, the boundary the `>=` is about. The `||` survived because no test passes `citizen = false`. Each survivor says which test is missing.

**5. Kill them.** Add the tests:

```haxe
	function testAdult() {
		Assert.isTrue(Calc.isAdult(30));
		Assert.isFalse(Calc.isAdult(5));
		Assert.isTrue(Calc.isAdult(18));
		Assert.isFalse(Calc.isAdult(17));
	}

	function testVote() {
		Assert.isTrue(Calc.canVote(30, true));
		Assert.isFalse(Calc.canVote(30, false));
		Assert.isTrue(Calc.canVote(18, true));
	}
```

and run again:

```
$ haxelib run hxmutate
hxmutate: 5 mutants to run, about 3 s
[1/5] Killed EqualityOperator src/Calc.hx:3 age > 18
[2/5] Killed EqualityOperator src/Calc.hx:3 age < 18
[3/5] Killed EqualityOperator src/Calc.hx:7 age > 18
[4/5] Killed EqualityOperator src/Calc.hx:7 age < 18
[5/5] Killed LogicalOperator src/Calc.hx:7 age >= 18 || citizen
hxmutate: 5 mutants, 5 killed, 0 timeout, 0 survived, 0 compile errors
mutation score: 100.0%
report: reports/mutation.html
```

On a bigger project, work one file at a time: `haxelib run hxmutate --mutate src/Calc.hx` runs only that file's mutants.

## Two set-ups

Both were run with hxmutate 0.2.0, installed from its zip into an empty haxelib folder.

### A library whose `test.hxml` runs from its own `test/` folder

```
mylib/
  hxmutate.json
  src/mylib/Stack.hx
  test/Main.hx
  test/test.hxml
```

`test/test.hxml` only works from `test/` (it says `-cp ../src`), and builds for Neko:

```
-cp ../src
-cp .
-lib utest
-main Main
-neko ../bin/test.n
--cmd neko ../bin/test.n
```

`dir` names the folder the build and the tests run in, and `hxml` is relative to it. In the library's folder, `hxmutate.json` is:

```json
{ "dir": "test", "hxml": "test.hxml" }
```

File names in `mutate` and in the report stay relative to the project folder, wherever `dir` is, so the default `src/**/*.hx` finds `src/mylib/Stack.hx`.

```
$ haxelib run hxmutate
hxmutate: 7 mutants to run, about 1 s
[1/7] Killed EqualityOperator src/mylib/Stack.hx:12 items.length > limit
[2/7] Killed EqualityOperator src/mylib/Stack.hx:12 items.length < limit
[3/7] Killed ConditionalExpression src/mylib/Stack.hx:12 true
[4/7] Killed ConditionalExpression src/mylib/Stack.hx:12 false
[5/7] Killed BooleanLiteral src/mylib/Stack.hx:13 true
[6/7] Killed BooleanLiteral src/mylib/Stack.hx:15 false
[7/7] Survived EqualityOperator src/mylib/Stack.hx:23 items.length != 0
hxmutate: 7 mutants, 6 killed, 0 timeout, 1 survived, 0 compile errors
mutation score: 85.7%
report: reports/mutation.html
```

Because the hxml has `-neko`, Haxe compiles once with every mutant in the build, and `neko ../bin/test.n` is what runs for each mutant. The survivor is `isEmpty()` (`items.length == 0`), which this test never calls.

### Lime's tools tests

Lime's `tests/tools/test.hxml` builds a plain Neko program and runs 300 tests in about 5 seconds: no native library, no window. It needs `format`, `hxp` and `utest` installed, as `tests/tools/README.md` in Lime says. In the root of a Lime checkout, create `hxmutate.json`:

```json
{"dir": "tests/tools", "hxml": "test.hxml", "mutate": ["src/lime/tools/ConfigData.hx"]}
```

`--mutate` replaces `mutate` for one run, so a first look can be wider than the file you will work on. `--list` on all of `src/lime/tools` runs no test (the first three of its lines, and its count):

```
$ haxelib run hxmutate --list --mutate "src/lime/tools/*.hx"
a042067c81b0 src/lime/tools/AndroidHelper.hx:16:7 ConditionalExpression project.environment.exists("ANDROID_SDK") -> true
8f4957c431e9 src/lime/tools/AndroidHelper.hx:16:7 ConditionalExpression project.environment.exists("ANDROID_SDK") -> false
bf43f571fac1 src/lime/tools/AndroidHelper.hx:23:7 EqualityOperator project.keystore != null -> project.keystore == null
...
3201 mutants in 29 files
```

Then take one small file, `Keystore.hx`, all the way. Haxe builds the tests once with its 17 mutants, and each mutant is then one run of `neko bin/tools-tests.n`:

```
$ haxelib run hxmutate --mutate src/lime/tools/Keystore.hx
hxmutate: 17 mutants to run, about 2 min
[1/17] Survived EqualityOperator src/lime/tools/Keystore.hx:26 keystore == null
[2/17] Survived ConditionalExpression src/lime/tools/Keystore.hx:26 true
[3/17] Survived ConditionalExpression src/lime/tools/Keystore.hx:26 false
[4/17] Survived EqualityOperator src/lime/tools/Keystore.hx:28 keystore.path == null
[5/17] Survived LogicalOperator src/lime/tools/Keystore.hx:28 keystore.path != null || keystore.path != ""
[6/17] Survived ConditionalExpression src/lime/tools/Keystore.hx:28 true
[7/17] Survived ConditionalExpression src/lime/tools/Keystore.hx:28 false
[8/17] Survived EqualityOperator src/lime/tools/Keystore.hx:28 keystore.path == ""
[9/17] Timeout EqualityOperator src/lime/tools/Keystore.hx:29 keystore.password == null
[10/17] Timeout ConditionalExpression src/lime/tools/Keystore.hx:29 true
[11/17] Timeout ConditionalExpression src/lime/tools/Keystore.hx:29 false
[12/17] Timeout EqualityOperator src/lime/tools/Keystore.hx:30 keystore.alias == null
[13/17] Timeout ConditionalExpression src/lime/tools/Keystore.hx:30 true
[14/17] Timeout ConditionalExpression src/lime/tools/Keystore.hx:30 false
[15/17] Timeout EqualityOperator src/lime/tools/Keystore.hx:31 keystore.aliasPassword == null
[16/17] Survived ConditionalExpression src/lime/tools/Keystore.hx:31 true
[17/17] Survived ConditionalExpression src/lime/tools/Keystore.hx:31 false
hxmutate: 17 mutants, 0 killed, 7 timeout, 10 survived, 0 compile errors
mutation score: 41.2%
report: reports/mutation.html
```

The statuses and the time are those of one run on one machine; yours will differ, most of all the times, which depend on how busy the machine is. A `Timeout` is confirmed by a second run at three times the limit, so a busy machine rarely makes a survivor look detected. To work on a file for good, put it in `mutate` in `hxmutate.json` (the `ConfigData.hx` above) and open `reports/mutation.html` to see each survivor in the source.
hxmutate writes `.hxmutate/` and `reports/` in the Lime checkout, and the tests write `tests/tools/bin/`; none of them is tracked by Lime's `.gitignore`, so add them to `.git/info/exclude`.

## Configuration

`hxmutate.json` is a JSON object. Only `hxml` is required.

| Field | Default | Meaning |
| --- | --- | --- |
| `hxml` | (required) | The hxml that builds and runs the tests, relative to `dir`. It must exist. |
| `dir` | `.` | The folder the build and the tests run in, relative to the project folder. |
| `run` | from the hxml | The command for one test run, as a list: the program, then its arguments. It runs in `dir`. |
| `mutate` | `["src/**/*.hx"]` | Glob patterns for the source files to mutate, relative to the project folder, with forward slashes. `**` matches any folders, `*` any characters within one name, `?` one character. The list must not be empty. |
| `timeoutMS` | `5000` | Added to the timeout, in milliseconds (see [Outcomes](#outcomes-and-the-score)). A number, 0 or more. |
| `timeoutFactor` | `1.5` | Multiplies the baseline time in the timeout. A number, more than 0. |
| `dryRunTimeoutMinutes` | `5` | The longest the baseline may take. A baseline that takes longer is stopped, and that is an error. |
| `thresholds.break` | none | The lowest acceptable mutation score, 0 to 100. Below it, the exit status is 1 (see [Exit codes](#exit-codes)). `thresholds` takes no other field. |
| `reportDir` | `reports` | Where the report files go, relative to the project folder (or an absolute path). |

The names follow [Stryker](https://stryker-mutator.io)'s where Stryker has the same setting.

A missing or unreadable `hxmutate.json`, a missing `hxml` field, a value of the wrong kind and an unknown field are all errors (exit status 2); the message names the file and the field.

A bigger example:

```json
{
  "dir": "test",
  "hxml": "test.hxml",
  "mutate": ["src/**/*.hx", "extra/Math.hx"],
  "timeoutMS": 2000,
  "timeoutFactor": 2,
  "dryRunTimeoutMinutes": 10,
  "thresholds": { "break": 80 },
  "reportDir": "build/mutation"
}
```

### How the hxml runs the tests

| The hxml has | The build | Each test run |
| --- | --- | --- |
| `--interp` or `--run` | none is kept: Haxe compiles and runs in one step | `haxe` with the hxml, so every run compiles again |
| `-neko FILE` or `--neko FILE` | once, by `haxe` with the hxml without its `--cmd` lines | the hxml's `--cmd` lines in order, or `neko FILE` when it has none |

With `run` set in `hxmutate.json`, each test run is that command instead. A compiled build is made once per run of hxmutate, however many mutants there are, and its time is no part of the baseline or of a timeout. hxmutate also reads the hxml files that your hxml includes.

Any other target (`-cpp`, `-hl`, `-js` and the rest), `--next`, `--each` and `--connect` stop the run with an error that names the line of the hxml.

## Command line

`haxelib run hxmutate` works on the folder you run it from, and takes these options:

| Option | Meaning |
| --- | --- |
| `--version` | Print `hxmutate` and the version (`hxmutate 0.2.0`) and exit with status 0. |
| `--list` | Print one line per mutant, then the count, and exit with status 0. No test runs and no report is written. A mutant that doesn't type-check has ` CompileError` at the end of its line. |
| `--mutate PATTERN` | For this run, this pattern replaces `mutate` from `hxmutate.json`. It can be given any number of times. |

With no mutant to list, `--list` is an error, as a run is: it prints `hxmutate: error: nothing to mutate: mutate matches 0 files` and exits with status 2.

```
$ haxelib run hxmutate --list --mutate src/Nope.hx
hxmutate: error: nothing to mutate: mutate matches 0 files
```

An option hxmutate doesn't know is an error that names it (`hxmutate: error: unknown option --bogus`, exit status 2).

## Mutators

0.2.0 has four mutators, all of them type-safe: every mutant they make type-checks whenever the original does. Each mutator's name is Stryker's name for the same change, and the report uses it. No mutant is the same as the code it replaces.

**EqualityOperator**

| Original | Mutants |
| --- | --- |
| `a == b` | `a != b` |
| `a != b` | `a == b` |
| `a < b` | `a <= b`, `a >= b` |
| `a <= b` | `a < b`, `a > b` |
| `a > b` | `a >= b`, `a <= b` |
| `a >= b` | `a > b`, `a < b` |

`if (count >= limit)` gives two mutants, `if (count > limit)` and `if (count < limit)`.

**LogicalOperator**

`a && b` becomes `a || b`, and `a || b` becomes `a && b`. `if (ready && visible)` gives one mutant, `if (ready || visible)`. When `b` assigns a variable, the expression is left alone: the mutant would use the variable without assigning it.

**ConditionalExpression**

The condition of an `if`, a `while`, a `do … while` and a ternary `?:` is replaced, once by `true` and once by `false`. The condition of a `while` or `do … while` loop is replaced only by `false`, since `true` only makes a loop that never ends. `if (x > 0) a() else b();` gives two mutants, `if (true) a() else b();` and `if (false) a() else b();`.

A condition that is already the literal `true` or `false` is not replaced (BooleanLiteral changes those), and neither is one that assigns a variable: `while ((line = next()) != null) use(line);` gives no ConditionalExpression mutant.

**BooleanLiteral**

`true` becomes `false`, `false` becomes `true`, and `!x` becomes `x`. `return !list.isEmpty();` gives one mutant, `return list.isEmpty();`. The `true` of `while (true)` is left alone: with `false`, a function that returns from inside the loop no longer compiles.

### Type safety

A mutant that does not type-check never stops the other mutants from running: hxmutate reads the compiler's errors, leaves the mutant (or, when the compiler reports the error elsewhere, every mutant of the function or file the error is in) out of the build, and reports it as `CompileError` with the compiler's message and where it was reported. This is rare with these mutators. One case is an abstract that overloads `@:op(A < B)` but not the comparison a mutant needs; another is a class under `@:nullSafety`, where `if (s != null)` becoming `if (true)` makes `s.length` a null-safety error.

If the compiler's error names no file with mutants, hxmutate builds once more with no mutant at all and stops with `the test build doesn't compile`, or with `a mutant breaks the test build and the compiler doesn't say which`, followed by the compiler's output.

### What is left alone

- macro functions, and code inside `macro` expressions;
- code that a macro brings from somewhere else: an expression is mutated only when its position is inside the field it is compiled in;
- code that a `#if` excludes from the test build;
- code inside string interpolation (`'${a > b}'`);
- anything marked `@:noMutate`, see below;
- files that `mutate` doesn't match, and classes your test build doesn't compile. A file that `mutate` matches but nothing in the build refers to has no mutants; the summary says how many such files there are (`hxmutate: 21 files match mutate but are not in the test build`).

`inline` functions are mutated: the mutant goes wherever the function is inlined. A place in the source gives its mutants once, however many times the build compiles it: an `inline` function, a `@:generic` class and a class that a macro copies for each type parameter all give one mutant per place, and switching it on changes every copy.

### `@:noMutate`

`@:noMutate` keeps code from being mutated:

```haxe
@:noMutate                       // on a class: no mutants in the class
class Skipped { /* ... */ }

class Calc {
	@:noMutate                   // on a field: no mutants in that field
	public static function ignored(a:Int, b:Int):Bool {
		return a == b;
	}

	public static function f(a:Int, b:Int):Bool {
		return @:noMutate (a == b);   // on an expression: no mutants in that expression
	}
}
```

`@:noMutate("EqualityOperator", "LogicalOperator")` limits the suppression to the mutators it names. With `@:noMutate("ConditionalExpression")` on a function containing `if (a && b)`, the `&&` is still mutated and the condition is not replaced. A name that isn't a mutator is a compile error that names it.

## Outcomes and the score

Each mutant ends with one status, Stryker's name for it:

| Status | Meaning |
| --- | --- |
| `Killed` | The test run exited with a non-zero status. |
| `Survived` | The test run exited with status 0: your tests didn't notice the change. |
| `Timeout` | The run took longer than `baseline × timeoutFactor + timeoutMS`, and hxmutate stopped it. Then the mutant is run once more with three times that limit: `Timeout` only if that run is stopped too. A mutant whose second run ends in time gets `Killed` or `Survived` from its exit status, so a busy machine doesn't turn a survivor into a detected mutant. A mutant that makes the tests loop forever is detected. |
| `CompileError` | The mutant doesn't type-check. |

The mutation score is the share of mutants detected, `Killed` plus `Timeout`, out of all mutants except `CompileError`, as a percentage with one decimal. With 42 mutants, of which 35 are killed, 2 time out and 5 survive, the score is 88.1%. With no mutant to count, the score is `n/a`, and no threshold applies.

Before any mutant, the tests run once with no mutant active. If they fail, hxmutate stops and says that the tests must pass before mutation testing:

```
$ haxelib run hxmutate
hxmutate: error: the tests fail with no mutant active; they must pass before mutation testing.
```

followed by the test output (and exit status 2). The time the baseline took is the `baseline` in the timeout. The baseline run is stopped only after `dryRunTimeoutMinutes`.

How it works: all mutants are compiled into one build. Each has an id, and a test run has at most one mutant active, named by the environment variable `HXMUTATE_ACTIVE`; with it unset, empty or naming no mutant, the build behaves exactly as your source does. Mutants are listed, run and reported in order of file path, then position in the file. An id is 12 hex digits made from the file, the function, the mutator, the original code, the replacement and the number of identical mutants before it, so an edit to one function leaves the ids in every other function as they were. `haxelib run hxmutate --list` shows the ids of your source.

## Report

hxmutate writes two files into `reportDir`, and prints the summary:

```
hxmutate: 42 mutants, 35 killed, 2 timeout, 5 survived, 0 compile errors
mutation score: 88.1%
report: reports/mutation.html
```

A line for each mutant, `[number/total] status mutator file:line replacement`, is printed as the run goes, after a line that says how many test runs there will be and how long they take if each takes as long as the baseline.

- `mutation.json` is a report in the format of Stryker's [mutation-testing-report-schema](https://github.com/stryker-mutator/mutation-testing-elements/tree/master/packages/report-schema) (schema version 2), with `language` set to `haxe` and `framework` set to `{"name": "hxmutate", "version": "0.2.0"}`. Every mutant has its id, its mutator name, its status, the replacement text and its location in the original source: line and column of its start and end. Each file carries its source. A `CompileError` mutant has the compiler's message as `statusReason`; the others that were run have their `duration` in milliseconds: the time of the run that decided the status, which for a mutant stopped at the limit is its second run at three times the limit.
- `mutation.html` shows the same report with Stryker's [mutation-testing-elements](https://github.com/stryker-mutator/mutation-testing-elements), and opens in a browser from disk, with no server. The page loads version 3.9.0 of the elements script from a CDN (unpkg), so it needs a network connection to show the report.

hxmutate keeps its working files in `.hxmutate/` in the project folder, and removes them when it exits. A run that stops with exit status 2 writes no report and doesn't create `reportDir`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The run finished, and either no `thresholds.break` is set or the score is at or above it. `--list` and `--version` also exit with 0. |
| `1` | The run finished, and the score is below `thresholds.break`. The message gives the score and the threshold. |
| `2` | hxmutate could not run: a configuration error, an unknown option, a test build that doesn't compile, a failing baseline, or nothing to mutate. The message goes to stderr as `hxmutate: error: MESSAGE`. |

So `{"thresholds": {"break": 80}}` makes `haxelib run hxmutate` usable as a gate in CI:

```
$ haxelib run hxmutate
...
hxmutate: 5 mutants, 2 killed, 0 timeout, 3 survived, 0 compile errors
mutation score: 40.0%
report: reports/mutation.html
hxmutate: mutation score 40.0% is below thresholds.break, 80
$ echo $?
1
```

A run with no mutants is an error, so that nothing tested never passes a threshold.

## Limits of 0.2.0

- **Neko and `--interp` only.** Your test build must run on Haxe's interpreter or build a Neko file. Other targets (HashLink, hxcpp, JS) aren't supported yet, and which come first isn't decided.
- Only the four mutators above. Mutators that can produce mutants that don't type-check (`ArithmeticOperator`, `StringLiteral`, `BlockStatement`, `UnaryOperator`, `UpdateOperator`) are planned.
- **No coverage analysis.** Every mutant runs your whole test build, so there is no `NoCoverage` status, and no incremental run that re-tests only changed code.
- **No workers.** One mutant is tested at a time; several at once, and continuing a run that was stopped, are planned.
- No Lime or OpenFL project files (`project.xml`): hxmutate runs a plain hxml.
- No upload to the Stryker Dashboard.

### Known limitations

- **Windows, with a `haxe` that is a `.cmd` shim** (lix, the npm `haxe` package): hxmutate starts it through `cmd /c`. When a test run is stopped by the timeout, only the `cmd` is stopped, and the `haxe` it started can keep running. Check Task Manager after a run that reports `Timeout` mutants and end a stray `haxe.exe`. Process control is planned for 0.5.0. A standard `haxe.exe` is not affected.

## Building from source

In a checkout of the source, with Haxe and Neko installed (the code is in `.phasor/work/` in a Phasor repository, or at the top of an export):

```
haxe run.hxml          # builds run.n, the runner
haxe test.hxml         # runs hxmutate's own tests (needs utest; about 35 seconds)
haxe tools/pack.hxml   # builds run.n and the haxelib zip, dist/hxmutate-<version>.zip
```

The zip holds `haxelib.json`, `run.n`, `src/`, `README.md`, `LICENSE` and `CHANGELOG.md`. `run.n` is build output and isn't kept in the source, so a checkout works as a library (`haxelib dev hxmutate <folder>`) only after `haxe run.hxml`.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## License

MIT. See [LICENSE](LICENSE).
