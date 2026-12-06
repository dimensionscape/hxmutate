# hxmutate

Mutation testing for Haxe.

hxmutate makes small changes to your code, like turning `>=` into `>`, and runs your tests against each one. If the tests still pass, they aren't really checking that line. Those changes are called mutants, and the ones your tests miss are the interesting part.

It was loosely inspired by [Stryker](https://stryker-mutator.io).

```
$ haxelib run hxmutate
hxmutate: 5 mutants to run, about 9 s
[1/5] Survived EqualityOperator src/Calc.hx:3 age > 18
[2/5] Killed EqualityOperator src/Calc.hx:3 age < 18
[3/5] Survived EqualityOperator src/Calc.hx:7 age > 18
[4/5] Killed EqualityOperator src/Calc.hx:7 age < 18
[5/5] Survived LogicalOperator src/Calc.hx:7 age >= 18 || citizen
hxmutate: 5 mutants, 2 killed, 0 timeout, 3 survived, 0 no coverage, 0 compile errors
mutation score: 40.0% (40.0% of covered)
report: reports/mutation.html
```

## Install

```
haxelib install hxmutate
```

You need Haxe 4.3 and Neko on your `PATH`, and tests that exit with a non-zero status when they fail (utest does). For now the tests have to run on `--interp` or build for Neko.

Tested with Haxe 4.3.7, Neko 2.4.1 and utest 1.13.2, on Windows and Linux.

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

The `&&` to `||` mutant survived because nothing tested a non-citizen, which `canVote(30, false)` now does. Run everything again and all five are killed.

Some survivors can't be killed. In a loop that counts up by one, `i < n` and `i != n` act the same. Put the mutant in `ignore` with a reason and it stops coming back:

```json
{ "hxml": "test.hxml", "ignore": [{ "id": "6f1d09c2a4be", "reason": "i != n is the same as i < n here" }] }
```

To see the mutants without running anything, use `haxelib run hxmutate --list`. On a big project, work through one file at a time with `--mutate src/Calc.hx`.

Add `reports/` and `.hxmutate/` to your `.gitignore`.

## Tests in their own folder

If your `test.hxml` only works from inside `test/` (it says `-cp ../src`, say), use `dir`:

```json
{ "dir": "test", "hxml": "test.hxml" }
```

The build and the tests run in `test/`. Paths in `mutate` and in the report stay relative to the project root, so the default `src/**/*.hx` still finds your code.

If the hxml builds for Neko (`-neko`), Haxe compiles once with every mutant in the build, and each mutant is one run of the Neko program. That's much faster than `--interp`, which compiles again for every mutant.

## Lime's tools tests

Lime's `tests/tools` suite is a plain Neko build that runs 300 tests in about 5 seconds. Install `format`, `hxp` and `utest` as its README says, then put this in the root of your Lime checkout:

```json
{"dir": "tests/tools", "hxml": "test.hxml", "mutate": ["src/lime/tools/ConfigData.hx"]}
```

`ConfigData.hx` has 176 mutants and takes about 6 minutes. For a quicker first run, try a smaller file:

```
$ haxelib run hxmutate --mutate src/lime/tools/Asset.hx
hxmutate: 14 mutants to run, about 2 min
[1/14] Killed BooleanLiteral src/lime/tools/Asset.hx:27 setDefaults
...
hxmutate: 25 mutants, 8 killed, 0 timeout, 6 survived, 11 no coverage, 0 compile errors
mutation score: 32.0% (57.1% of covered)
```

That took 42 seconds.

All of `src/lime/tools` is 3,201 mutants. `--list --mutate "src/lime/tools/*.hx"` shows them without running anything.

Lime's `.gitignore` doesn't cover `.hxmutate/`, `reports/` or `tests/tools/bin/`, so add them to `.git/info/exclude`.

## Configuration

Only `hxml` is required.

| Field | Default | |
| --- | --- | --- |
| `hxml` | | The hxml that builds and runs your tests, relative to `dir` |
| `dir` | `.` | Folder the build and tests run in |
| `run` | from the hxml | Command for one test run, as a list: `["neko", "bin/test.n"]` |
| `mutate` | `["src/**/*.hx"]` | Files to mutate, as glob patterns |
| `timeoutMS` | `5000` | Added to the time limit for each test run |
| `timeoutFactor` | `1.5` | Multiplies the baseline time in the time limit |
| `dryRunTimeoutMinutes` | `5` | Longest the first, unmutated test run may take |
| `thresholds.break` | none | Fail with exit code 1 below this score (0 to 100) |
| `reportDir` | `reports` | Where the reports go |
| `coverageAnalysis` | `perTest` | `off`, `all` or `perTest`: how much the first run records |
| `testSelection` | `class` | `class` or `method`: run whole test classes, or only the methods that reach a mutant |
| `tests` | all | Test name patterns, `*` for anything and `!` to leave out: `["math.*", "!math.Matrix4Test.*"]` |
| `ignoreStatic` | `false` | Skip mutants reached only outside tests, like static initialisers |
| `ignore` | none | Mutants to skip, each with an `id` and a `reason` |

With utest, hxmutate finds which tests reach each mutant with no setup, and runs a mutant against only those, stopping at the first failure. A mutant no test reaches isn't run.

Unknown fields and wrong types are errors, so typos don't get silently ignored.

hxmutate reads the hxml you point it at, as it is. You don't need a second copy or an extra library in it. Targets other than Neko and `--interp`, and `--next`, `--each` and `--connect`, are rejected with the line they're on.

## Command line

| | |
| --- | --- |
| `--list` | Print every mutant with its id, and exit without running tests |
| `--mutate PATTERN` | Mutate these files instead of `mutate`, for this run. Can be repeated |
| `--only ID` | Run just this mutant, with no report. Can be repeated |
| `--tests PATTERN` | Run only matching tests, instead of `tests`. Can be repeated |
| `--version` | Print the version |

## Mutators

- **EqualityOperator** swaps `==` and `!=`, and turns `<` into `<=` and `>=` (and likewise for the others).
- **LogicalOperator** swaps `&&` and `||`.
- **ConditionalExpression** replaces the condition of an `if`, `?:`, `while` or `do while` with `true` and with `false`. Loops only get `false`.
- **BooleanLiteral** swaps `true` and `false`, and turns `!x` into `x`.

These four can't produce code that fails to compile, with a couple of rare exceptions (an abstract that only overloads some comparisons, or `@:nullSafety`). When it does happen, that mutant is reported as `CompileError` and the rest still run.

Macros, code inside `macro` blocks, string interpolation, and code your test build doesn't compile are left alone. An `inline` function or a generic class gets one set of mutants, however many times it's compiled.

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

The time limit is `baseline × timeoutFactor + timeoutMS`, where the baseline is how long your tests take with no mutant. A mutant that hits the limit gets a second try at three times the limit, so a busy machine doesn't turn a survivor into a timeout.

The score is killed plus timeouts, out of everything except compile errors and ignored mutants. The score in brackets also leaves out `NoCoverage`, so it judges only the code your tests reach. Before any mutant runs, your tests must pass on their own; if they don't, hxmutate stops.

Exit codes: `0` when the run finished (and the score met `thresholds.break`, if set), `1` when the score is below it, `2` when hxmutate couldn't run at all. Finding nothing to mutate is also a `2`, so an empty run can't pass a CI gate.

## Reports

`reports/mutation.json` uses the [mutation-testing-report-schema](https://github.com/stryker-mutator/mutation-testing-elements/tree/master/packages/report-schema) format (version 2). `reports/mutation.html` shows it in a browser, straight from disk. The page loads its viewer script from unpkg, so it needs a network connection.

`reports/survivors.txt` lists the mutants the tests missed. In `mutation.json`, each mutant has `coveredBy`, the tests that reach it, and `killedBy`, the test that failed.

## Not there yet

- Targets other than Neko and `--interp` (hxcpp, HashLink, JS)
- Running several mutants at once, and resuming a stopped run
- Building from Lime and OpenFL `project.xml` files
- More mutators (arithmetic, strings, blocks, unary and update operators)

On Windows, if `haxe` is a `.cmd` shim (lix, or the npm package), a test run that times out can leave a `haxe.exe` running. Check Task Manager after a run with timeouts. A normal `haxe.exe` install isn't affected.

## Building from source

```
haxe run.hxml          # builds run.n
haxe test.hxml         # runs hxmutate's own tests (needs utest)
haxe tools/pack.hxml   # builds the haxelib zip into dist/
```

[CHANGELOG.md](CHANGELOG.md) lists what changed in each version.

## License

MIT
