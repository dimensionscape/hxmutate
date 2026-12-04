# hxmutate

Mutation testing for Haxe. hxmutate makes small deliberate changes ("mutants") to your source, runs your own tests against each one, and reports which changes your tests failed to notice. A surviving mutant points at code whose behaviour no test pins down.

```
$ haxelib run hxmutate
[1/14] Killed EqualityOperator src/Calc.hx:5 age > 18
[2/14] Killed EqualityOperator src/Calc.hx:5 age < 18
[3/14] Survived LogicalOperator src/Calc.hx:9 a || b
...
hxmutate: 14 mutants, 10 killed, 1 timeout, 3 survived, 0 compile errors
mutation score: 78.6%
report: reports/mutation.html
```

You don't change your `.hxml`, add a library to it or keep a second copy of it: hxmutate uses the one you point it at, as it is.

## Requirements

- Haxe and Neko, both on your `PATH`. The runner is a Neko program (`run.n`).
- A test build that runs on Haxe's interpreter (`--interp`) and exits with a non-zero status when a test fails. utest does this.

v0.1 was tried with Haxe 4.3.7, Neko 2.4.1 and utest 1.13.2, on Windows. Other versions and systems are untested.

## Install

```
haxelib install hxmutate
```

To install from a zip instead (see [Building from source](#building-from-source)):

```
haxelib install hxmutate-0.1.0.zip
```

## Quick start

In your project's folder, next to your test `.hxml`, create `hxmutate.json`:

```json
{ "hxml": "test.hxml" }
```

where `test.hxml` builds and runs your tests with `--interp`, for example:

```
-cp src
-cp test
-lib utest
-main TestMain
--interp
```

Then run:

```
haxelib run hxmutate
```

hxmutate runs your tests once with no mutant active (the baseline), then once per mutant, then writes the report into `reports/` and prints a summary. The summary's last line names the report: open `reports/mutation.html` in a browser.

`haxelib run hxmutate` always works on the folder you run it from. It takes no other arguments in v0.1. You will probably want `reports/` in your `.gitignore`.

Each mutant is a full run of your test build, so a run takes about as long as your tests do, times the number of mutants.

## Configuration

`hxmutate.json` is a JSON object. Only `hxml` is required.

| Field | Default | Meaning |
| --- | --- | --- |
| `hxml` | (required) | The hxml that builds and runs the tests, relative to the project folder. It must exist. |
| `mutate` | `["src/**/*.hx"]` | Glob patterns for the source files to mutate, relative to the project folder, with forward slashes. `**` matches any folders, `*` any characters within one name, `?` one character. The list must not be empty. |
| `timeoutMS` | `5000` | Added to the timeout, in milliseconds (see [Outcomes](#outcomes-and-the-score)). A number, 0 or more. |
| `timeoutFactor` | `1.5` | Multiplies the baseline time in the timeout. A number, more than 0. |
| `thresholds.break` | none | The lowest acceptable mutation score, 0 to 100. Below it, the exit status is 1 (see [Exit codes](#exit-codes)). `thresholds` takes no other field. |
| `reportDir` | `reports` | Where the report files go, relative to the project folder (or an absolute path). |

The names follow [Stryker](https://stryker-mutator.io)'s where Stryker has the same setting.

A missing or unreadable `hxmutate.json`, a missing `hxml` field, a value of the wrong kind and an unknown field are all errors (exit status 2); the message names the file and the field.

A bigger example:

```json
{
  "hxml": "test.hxml",
  "mutate": ["src/**/*.hx", "extra/Math.hx"],
  "timeoutMS": 2000,
  "timeoutFactor": 2,
  "thresholds": { "break": 80 },
  "reportDir": "build/mutation"
}
```

## Mutators

v0.1 has four mutators, all of them type-safe: every mutant they make type-checks whenever the original does. Each mutator's name is Stryker's name for the same change, and the report uses it.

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

`a && b` becomes `a || b`, and `a || b` becomes `a && b`. `if (ready && visible)` gives one mutant, `if (ready || visible)`.

**ConditionalExpression**

The condition of an `if`, a `while`, a `do … while` and a ternary `?:` is replaced, once by `true` and once by `false`. The condition of a `while` or `do … while` is replaced only by `false`, since `true` only makes a loop that never ends. `if (x > 0) a() else b();` gives two mutants, `if (true) a() else b();` and `if (false) a() else b();`.

**BooleanLiteral**

`true` becomes `false`, `false` becomes `true`, and `!x` becomes `x`. `return !list.isEmpty();` gives one mutant, `return list.isEmpty();`.

A mutant that does not type-check never stops the other mutants from running: hxmutate leaves it out of the build and reports it as `CompileError`, with the compiler's message. This is rare with these mutators. One case is an abstract that overloads `@:op(A < B)` but not the comparison a mutant needs.

### What is left alone

- macro functions, and code inside `macro` expressions;
- code that a `#if` excludes from the test build;
- anything marked `@:noMutate`, see below;
- files that `mutate` doesn't match, and classes your test build doesn't compile: a source file that nothing in the build refers to isn't mutated.

`inline` functions are mutated: the mutant goes wherever the function is inlined.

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
| `Timeout` | The run took longer than `baseline × timeoutFactor + timeoutMS`, and hxmutate stopped it. A mutant that makes the tests loop forever is detected. |
| `CompileError` | The mutant doesn't type-check. |

The mutation score is the share of mutants detected, `Killed` plus `Timeout`, out of all mutants except `CompileError`, as a percentage with one decimal. With 42 mutants, of which 35 are killed, 2 time out and 5 survive, the score is 88.1%. With no mutant to count, the score is `n/a`, and no threshold applies.

Before any mutant, the tests run once with no mutant active. If they fail, hxmutate stops and says that the tests must pass before mutation testing. The time the baseline took is the `baseline` in the timeout. The baseline run has no time limit of its own.

How it works: all mutants are compiled into one build. Each has a number, assigned in order of file path, then position in the file, so the same source always gets the same numbers. A test run has at most one mutant active, named by the environment variable `HXMUTATE_ACTIVE`; with it unset, the build behaves exactly as your source does.

## Report

hxmutate writes two files into `reportDir`, and prints the summary:

```
hxmutate: 42 mutants, 35 killed, 2 timeout, 5 survived, 0 compile errors
mutation score: 88.1%
report: reports/mutation.html
```

A line for each mutant, `[number/total] status mutator file:line replacement`, is printed as the run goes.

- `mutation.json` is a report in the format of Stryker's [mutation-testing-report-schema](https://github.com/stryker-mutator/mutation-testing-elements/tree/master/packages/report-schema) (schema version 2), with `language` set to `haxe`. Every mutant has its mutator name, its status, the replacement text and its location in the original source: line and column of its start and end. Each file carries its source. A `CompileError` mutant has the compiler's message as `statusReason`; the others that were run have their `duration` in milliseconds.
- `mutation.html` shows the same report with Stryker's [mutation-testing-elements](https://github.com/stryker-mutator/mutation-testing-elements), and opens in a browser from disk, with no server. The page loads the elements script from a CDN (unpkg), so it needs a network connection to show the report.

While it runs, hxmutate keeps working files in `<reportDir>/.hxmutate`, and removes them when the report is written.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The run finished, and either no `thresholds.break` is set or the score is at or above it. |
| `1` | The run finished, and the score is below `thresholds.break`. The message gives the score and the threshold. |
| `2` | hxmutate could not run: a configuration error, a test build that doesn't compile, or a failing baseline. The message goes to stderr as `hxmutate: error: MESSAGE`. |

So `{"thresholds": {"break": 80}}` makes `haxelib run hxmutate` usable as a gate in CI.

## Limits of v0.1

- **`--interp` only.** Your test build must run on Haxe's interpreter. Compiled targets (HashLink, hxcpp, JS on Node) aren't supported yet, and which come first isn't decided.
- Only the four mutators above. Mutators that can produce mutants that don't type-check (`ArithmeticOperator`, `StringLiteral`, `BlockStatement`, `UnaryOperator`, `UpdateOperator`) are planned.
- Every mutant runs your whole test build: there's no coverage analysis, so no `NoCoverage` status, and no incremental runs that re-test only changed code.
- No upload to the Stryker Dashboard.

## Building from source

In a checkout of the source, with Haxe and Neko installed:

```
haxe run.hxml          # builds run.n, the runner
haxe test.hxml         # runs hxmutate's own tests (needs utest; about 30 seconds)
haxe tools/pack.hxml   # builds run.n and the haxelib zip, dist/hxmutate-<version>.zip
```

The zip holds `run.n`, `src/`, `haxelib.json`, `README.md` and `LICENSE`. `run.n` is build output and isn't kept in the source, so a checkout works as a library (`haxelib dev hxmutate <folder>`) only after `haxe run.hxml`.

## License

MIT. See [LICENSE](LICENSE).
