# hxmutate

hxmutate is a mutation testing tool for Haxe. It makes small deliberate changes ("mutants") to a project's source, runs the project's own tests against each one, and reports which changes the tests failed to notice. A surviving mutant points at code whose behaviour no test pins down.

This file is the scope of v0.1: the mutators that are always type-safe, all mutants in one build, a runner that judges by exit code, and a report in Stryker's format. Anything not described here is out of scope for v0.1 (see the last section).

## Running

hxmutate is a haxelib library. In a project's folder, `haxelib run hxmutate` reads `hxmutate.json` from that folder, runs the tests once with no mutant active, then once per mutant, and writes the report.

The project's own `.hxml` is used as it is: the user doesn't edit it, add a library to it or keep a second copy of it for mutation testing.

v0.1 supports test builds that run on Haxe's interpreter (`--interp`).

Example: a project whose `test.hxml` runs utest tests with `--interp`, and whose `hxmutate.json` is `{"hxml": "test.hxml"}`, is tested with `haxelib run hxmutate`, with no other setup.

Undecided: which compiled targets come after `--interp`, and in what order (HashLink, hxcpp, JS on Node).

## Configuration

`hxmutate.json` is a JSON object with these fields:

| Field | Required | Default | Meaning |
| --- | --- | --- | --- |
| `hxml` | yes | | The hxml that builds and runs the tests, relative to the project folder |
| `mutate` | no | `["src/**/*.hx"]` | Glob patterns for the source files to mutate |
| `timeoutMS` | no | `5000` | Added to the timeout, in milliseconds (see Outcomes) |
| `timeoutFactor` | no | `1.5` | Multiplies the baseline time in the timeout (see Outcomes) |
| `thresholds.break` | no | none | The lowest acceptable mutation score, 0 to 100 (see Exit status) |
| `reportDir` | no | `reports` | Where the report files go, relative to the project folder |

The names follow Stryker's where Stryker has the same setting, so a Stryker user recognises them.

A missing or unreadable `hxmutate.json`, a missing `hxml` field, or an unknown field is an error (see Exit status), and the message names the file and the field.

## Mutators

Only mutators whose every mutant type-checks whenever the original does are in v0.1. Each mutator's name is Stryker's name for the same change, and the report uses it. Source a pattern doesn't match is left alone.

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

Undecided: what happens when the operands are an abstract that overloads one comparison (`@:op(A < B)`) but not the one a mutant needs. See Type safety.

### LogicalOperator

`a && b` becomes `a || b`, and `a || b` becomes `a && b`.

Example: `if (ready && visible)` gives one mutant, `if (ready || visible)`.

### ConditionalExpression

The condition of an `if`, a `while`, a `do … while` and a ternary `?:` is replaced, once by `true` and once by `false`. The condition of a `while` or `do … while` loop is replaced only by `false`, since `true` only makes a loop that never ends.

Example: `if (x > 0) a() else b();` gives two mutants, `if (true) a() else b();` and `if (false) a() else b();`.

### BooleanLiteral

`true` becomes `false`, `false` becomes `true`, and `!x` becomes `x`.

Example: `return !list.isEmpty();` gives one mutant, `return list.isEmpty();`.

## What is mutated

Every expression in the files `mutate` matches is mutated, except:

- macro functions, and code inside `macro` expressions;
- code that a `#if` excludes from the test build;
- anything marked `@:noMutate` (see Suppression).

`inline` functions are mutated: the mutant goes wherever the function is inlined.

## Mutant switching

All mutants are compiled into one build. Each has a number, and the test build runs with at most one mutant active: the environment variable `HXMUTATE_ACTIVE` names it. With the variable unset, the build behaves exactly as the unmutated source does.

Example: `return a == b;` with mutant 17 on its `==` behaves as `return a != b;` when `HXMUTATE_ACTIVE=17`, and as `return a == b;` with any other value or none.

Numbers are assigned in order of file path, then position in the file, so the same source always gets the same numbers.

## Type safety

A mutant that does not type-check must never stop the other mutants from running. It is reported as `CompileError` and counted as the report schema counts that status.

Undecided: how hxmutate finds such mutants before the single build fails, since build macros run before typing. One option is typing each mutant alone with `Context.typeof` and leaving out the ones that fail. Another is building again without the mutants the compiler names.

## Baseline

Before any mutant, the tests run once with no mutant active. If they fail, hxmutate stops with an error (see Exit status) and says that the tests must pass before mutation testing. The time the baseline took is used in the timeout.

## Outcomes

Each mutant ends with one status, Stryker's name for it:

- `Killed`: the test run exited with a non-zero status.
- `Survived`: the test run exited with status 0.
- `Timeout`: the run took longer than `baseline × timeoutFactor + timeoutMS`, and hxmutate stopped it.
- `CompileError`: the mutant does not type-check (see Type safety).

The mutation score is the share of mutants detected, `Killed` plus `Timeout`, out of all mutants except `CompileError`, as a percentage with one decimal.

Example: 42 mutants, of which 35 are killed, 2 time out and 5 survive, score 88.1%.

## Report

hxmutate writes `mutation.json` and `mutation.html` into `reportDir`, and prints a summary.

- `mutation.json` is valid against Stryker's `mutation-testing-report-schema`, with `language` set to `haxe`. Every mutant has its mutator name, its status, the replacement text and its location in the original source: file, line and column of its start and end.
- `mutation.html` shows the same report with Stryker's `mutation-testing-elements`, so it opens in a browser with no server.

The summary, printed when the run ends:

```
hxmutate: 42 mutants, 35 killed, 2 timeout, 5 survived, 0 compile errors
mutation score: 88.1%
report: reports/mutation.html
```

Undecided: whether `mutation.html` includes the `mutation-testing-elements` script or loads it from a CDN.

## Suppression

`@:noMutate` keeps code from being mutated:

- on a class, no mutants in the class;
- on a field, no mutants in that field;
- on an expression, no mutants in that expression: `@:noMutate (a == b)`.

`@:noMutate("EqualityOperator", "LogicalOperator")` limits the suppression to the mutators it names. A name that isn't a mutator is a compile error that names it.

Example: with `@:noMutate("ConditionalExpression")` on a function containing `if (a && b)`, the `&&` is still mutated and the condition is not replaced.

## Exit status

- `0`: the run finished, and either no `thresholds.break` is set or the score is at or above it.
- `1`: the run finished, and the score is below `thresholds.break`. The message gives the score and the threshold.
- `2`: hxmutate could not run: a configuration error, a test build that doesn't compile, or a failing baseline. The message goes to stderr as `hxmutate: error: MESSAGE`.

## Out of scope for v0.1

These are planned and should not be built yet:

- mutators that can produce mutants that don't type-check: `ArithmeticOperator`, `StringLiteral`, `BlockStatement`, `UnaryOperator`, `UpdateOperator`;
- running only the tests that reach each mutant (coverage analysis), and the `NoCoverage` status;
- incremental runs that re-test only changed code;
- targets other than `--interp`;
- uploading to the Stryker Dashboard.
