# From a report to better tests

A report is for writing tests. hxmutate lists what the tests missed in a form a person or an agent can work down, re-tests one mutant after a test is written, and records the mutants that no test can kill. This file adds to `hxmutate.md` and `coverage.md`.

## The survivors list

With the report, hxmutate writes `survivors.txt` into `reportDir`: one line for each mutant that is `Survived` or `NoCoverage`, in the report's order, under a line for each file and each function.

```
src/Calc.hx
  Calc.sign
    Survived   6f1d09c2a4be 13:7 EqualityOperator x > 0 -> x >= 0   tests: CalcTest
  Calc.flag
    NoCoverage 91c4e07d55a0 36:10 BooleanLiteral true -> false
2 mutants to look at in 1 file
```

A line has the status, the id, the line and column, the mutator, the original and the replacement. A `Survived` line ends with the test classes that reach the mutant, when per-test coverage has them: those are the tests to strengthen. A `NoCoverage` line has none: that code needs a test of its own.

When nothing survived and everything was reached, the file holds the one line `0 mutants to look at`.

When the code of a file, a function or a mutant is compiled only under a `#if`, its line ends with the condition, such as `(only when !flash)`. A line shows only what the line above it doesn't. After `#elseif` or `#else`, the condition is the ones before it negated, joined with `&&`. A test written for that code has to be built under the same condition: on a target where the condition is false, the class or the method may be another one, or not exist.

```
src/openfl/geom/Point.hx (only when !flash)
  Point.equals
    Survived   4b2e90c1d7a3 158:10 LogicalOperator x == toCompare.x && y == toCompare.y -> x == toCompare.x || y == toCompare.y   tests: PointTest
```

## Testing one mutant again

`--only ID`, any number of times, runs just those mutants and prints their statuses. It builds, runs the baseline, and tests the mutants named; it writes no report and checks no threshold. The exit status is 0 when every mutant named is `Killed` or `Timeout`, and 1 otherwise.

An id that names no mutant is an error (see Exit status in `hxmutate.md`): after an edit to the mutant's function its id may have changed, and the message says to list them again with `--list`.

Example: `6f1d09c2a4be` survived. A test for `Calc.sign(0)` is added, and `haxelib run hxmutate --only 6f1d09c2a4be` prints `[1/1] Killed EqualityOperator src/Calc.hx:13 x >= 0` and exits with status 0.

With `builds` (see `builds.md`), `--only` tests each mutant named in every build that compiles it, and prints its status in each build. Its status, and so the exit status, is the one the builds give together (One status from several builds in `builds.md`). Every build runs its baseline first, so a new test that doesn't build, or fails, on one of the targets stops the run with that build's error.

Example: `builds` has `unit-neko` and `unit-cpp`, the same tests built for Neko and hxcpp. A test for `Point.equals` is added, and `--only 4b2e90c1d7a3` prints `Killed` for `unit-neko` and for `unit-cpp`. Had the test called a function that is only there `#if neko`, the `unit-cpp` build would have stopped the run with the compiler's error.

## Mutants no test can kill

Some mutants change nothing a test could see: `i < n` and `i != n` in a loop that counts up by one. `ignore` in `hxmutate.json` lists such mutants, each with a reason, so they stop coming back:

```json
{
  "hxml": "test.hxml",
  "ignore": [
    {"id": "6f1d09c2a4be", "reason": "equivalent: sign(0) is 0 either way"}
  ]
}
```

A mutant listed there is not run. Its status is `Ignored`, with the reason as its `statusReason`, and it is left out of the score as `CompileError` is. `id` and `reason` are both required, and a reason may not be empty.

The source isn't touched: this is for mutants in code the user doesn't want to mark with `@:noMutate`, or can't.

An entry whose id names no mutant is not an error, since code changes. The summary counts them: `hxmutate: 1 entry in ignore names no mutant`.

Example: with the `ignore` above, the summary's first line ends `… 5 survived, 0 no coverage, 1 ignored, 0 compile errors`, and `survivors.txt` no longer lists `6f1d09c2a4be`.
