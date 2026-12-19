# Incremental runs, and runs in parts

hxmutate reuses the results of an earlier run for code that hasn't changed, splits a run over several machines, and merges reports. This file adds to `hxmutate.md`, `coverage.md` and `workers.md`.

## Incremental runs

With `--incremental` (or `"incremental": true` in `hxmutate.json`), hxmutate keeps the result of every mutant in `.hxmutate/` when a run finishes, and the next run reuses a mutant's result when nothing it rests on has changed (see What a result rests on). The build is made or used again, and the baseline runs, as always (see Targets in `hxmutate.md`): they are how hxmutate knows what changed.

The summary says how many results were reused:

```
hxmutate: 3219 mutants: 3190 results reused, 29 to run
```

Example: after a full run, one function with 12 mutants is edited and a test class that covers 17 other mutants is edited. The next run with `--incremental` runs those 29 mutants and reuses the other 3190.

## What a result rests on

A mutant's earlier result is reused when all of these are as they were:

- the mutant: same id (see Ids in `hxmutate.md`);
- the source text of the function it is in;
- the set of tests that reach it, and the source file of each of those test classes;
- `hxmutate.json`, apart from `concurrency`, `reportDir` and `incremental`, and hxmutate's version.

A `NoCoverage` result rests on the first two and on no test reaching the mutant now.

Without per-test coverage, the tests that reach a mutant are all the tests: a change to any test file runs every mutant again.

Example: `Vector2.add` is unchanged and so is `math/Vector2Test.hx`, the only test class reaching its mutants; `Matrix3.hx` and its test changed. The mutants of `Vector2.add` keep their results.

## What a result doesn't rest on

A result doesn't rest on other code the tests go through. When a function that a test calls changes, and neither the mutant's function nor the test's file does, the result is reused although the test might now behave differently.

So a score for release comes from a run without `--incremental`, and `--force` with `--incremental` runs every mutant and saves fresh results.

Example: `Vector2.add` calls `MathUtil.round`, and `MathUtil.round` is edited. The mutants of `MathUtil.round` run again. The mutants of `Vector2.add` keep their earlier results.

## Runs in parts

`--shard K/N` runs the Kth of N parts of the mutants: the mutants whose id, read as a number, leaves the remainder K − 1 when divided by N. Each part builds, runs the baseline, and writes `mutation-KofN.json` and `survivors-KofN.txt`, the survivors list of its own mutants (see The survivors list in `reading.md`), and no `mutation.html`. The parts of one source don't overlap and together are every mutant, on any machines.

`thresholds.break` isn't checked for a part.

Example: `--shard 2/8` on each of eight machines, with K from 1 to 8, tests every mutant exactly once, and the second machine writes `reports/mutation-2of8.json` and `reports/survivors-2of8.txt`.

## Merging reports

`haxelib run hxmutate merge FILE… --out DIR` reads report files written by hxmutate and writes `mutation.json`, `mutation.html` and `survivors.txt` in `DIR`, and prints the summary of the merged report. `thresholds.break` from `hxmutate.json` in the current folder, if there is one, is checked against it.

A mutant that is in several files has the first status of these that any of them gives it: `Killed`, `Timeout`, `Survived`, `NoCoverage`, `Ignored`, `CompileError`. Its `coveredBy` and `killedBy` are the tests of all of them. `survivors.txt` is the survivors list of the merged report, with the same lines as a whole run's.

Files whose sources differ for the same file name are an error that names the file.

Example: `haxelib run hxmutate merge reports/mutation-1of2.json reports/mutation-2of2.json --out reports` writes a report with every mutant of both parts. A mutant in both a Neko report as `Survived` and an hxcpp report as `Killed` is `Killed`.
