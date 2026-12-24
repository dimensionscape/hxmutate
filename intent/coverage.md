# Coverage

hxmutate records which mutants the tests reach, and runs each mutant only against the tests that reach it. A mutant no test reaches isn't run at all. This file adds to `hxmutate.md`, and replaces its rule that every mutant runs against every test.

## Coverage analysis

`coverageAnalysis` in `hxmutate.json` says how much hxmutate records.

| Value | What the baseline records | What each mutant runs |
| --- | --- | --- |
| `"off"` | nothing | every test |
| `"all"` | which mutants the tests reach | every test, if it was reached |
| `"perTest"` (the default) | which tests reach each mutant | the tests that reach it (see Test selection) |

The baseline is still one run of the tests: recording is part of it.

`perTest` needs a test framework that hxmutate knows (see Tests). With any other, it works as `"all"`, and hxmutate says so once: `hxmutate: no test framework found: coverageAnalysis is "all"`.

Example: 3219 mutants, 300 tests that take 5.4 seconds together. With `"off"`, 3219 runs of 5.4 seconds. With `"all"`, the 1557 mutants no test reaches aren't run: 1662 runs of 5.4 seconds. With `"perTest"`, 1662 shorter runs.

## Reached

A mutant is reached when the code it replaces is run, whether or not the mutant would change the result.

Example: `if (a > 0 && b > 0)` is run once, with `a` equal to 0. The mutants on `a > 0`, on the `&&` and on the whole condition are reached. The mutants on `b > 0` are not: `&&` never got to it.

## NoCoverage

A mutant no test reaches has the status `NoCoverage` and is not run.

`NoCoverage` counts in the mutation score as not detected. The summary gives the count, and a second score for the mutants that were reached:

```
hxmutate: 3219 mutants, 1204 killed, 3 timeout, 453 survived, 1557 no coverage, 2 compile errors
mutation score: 37.5% (72.7% of covered)
report: reports/mutation.html
```

Example: in that summary, 1207 of 3217 mutants are detected (37.5%), and 1207 of the 1660 that were reached (72.7%). `thresholds.break` is compared with the first.

## Tests

hxmutate knows utest. A test is one test method of a utest case, named by its class, with its package, and its method: `math.Vector2Test.testAdd`.

The project's tests, its test runner and its hxml need no change for this.

Example: a project whose `TestMain` does `runner.addCase(new math.Vector2Test())` and `runner.run()` has per-test coverage with `{"hxml": "test.hxml"}` and nothing else.

## Test selection

With `perTest`, a mutant's run executes only the test classes that have a test reaching it. Every other class is skipped whole, with its `setupClass`.

`"testSelection": "method"` in `hxmutate.json` narrows that to the test methods that reach it. The default, `"class"`, keeps the tests of one class together, since they often share what `setupClass` made.

A selected class also brings the classes it depends on (utest's `@:depends`).

Example: a mutant in `Vector2.add` is reached by `math.Vector2Test.testAdd` and by nothing else. Its run executes the 16 tests of `math.Vector2Test` and no other class. With `"testSelection": "method"`, it executes one test.

The timeout of such a run comes from the tests it runs: `(time to start + their baseline times) × timeoutFactor + timeoutMS`.

Example: the tests start in 0.3 seconds and `math.Vector2Test` took 0.1 seconds in the baseline. With the default settings, the mutant's run is stopped after 5.6 seconds.

## A run that tests nothing

A mutant's run that was given tests and ran none of them is never a verdict: hxmutate runs that mutant again against every test.

Example: a mutant reached only by `math.Vector2Test.testAdd`, in a project whose runner adds that case only under some condition the mutant run doesn't meet: the selected run executes no test, so the mutant is run with every test, and its status comes from that run.

If no test starts in a run against every test either, hxmutate runs one test with no mutant active, the quickest, and runs it once more if it doesn't start. If it still doesn't, the tests can't run any more, whatever the mutant: the mutant gets no result, and hxmutate stops with an error. If it does start, the mutant is what kept the tests from running, and its status comes from its own run.

Example: a library the test program loads is deleted halfway through a run. The next mutant's run exits with status 1 before any test, and so does the run with no mutant: `hxmutate: error: the tests no longer start, even with no mutant active (exit status 1)`. The mutants left are not `Killed`: they have no result, and the next run continues with them.

## Code that runs outside tests

A mutant reached only outside tests (in a static initialiser, while the application starts, in `setupClass`, between two tests) runs against every test: no test can be said to cover it.

A mutant reached both outside tests and inside some runs only against those.

With `"ignoreStatic": true`, a mutant reached only outside tests is not run. Its status is `Ignored`, with the `statusReason` `reached only outside tests (ignoreStatic)`, and it is left out of the score as `CompileError` is.

Before the mutants run, hxmutate says how many there are:

```
hxmutate: 29 mutants are reached only outside tests: each runs every test
```

Example: a lookup table built in `static var table = build();` is reached once, before the first test. Its mutants run against all 300 tests, or are `Ignored` with `ignoreStatic`.

## Choosing tests

`tests` in `hxmutate.json` is a list of patterns for test names, where `*` stands for any characters. Only tests that match take part: in the baseline and in every mutant's run. A pattern that starts with `!` takes tests out again. A list of only such patterns takes them out of all the tests. `--tests PATTERN` on the command line, any number of times, replaces the list for one run.

A mutant only other tests reach is `NoCoverage`.

`tests` needs a framework hxmutate knows. Without one it is an error (see Exit status in `hxmutate.md`).

Example: `"tests": ["math.*", "!math.Matrix4Test.*"]` runs the tests of every class in the `math` package but `Matrix4Test`. A mutant in `lime/utils/Bytes.hx` that only `utils.BytesTest` reaches is `NoCoverage` in that run.

Example: `"tests": ["!media.OpenALTest.*"]` runs every test but those of `OpenALTest`.

## First failure

With `perTest`, a mutant's run stops at the first test that fails: the mutant is `Killed`, and the rest of its tests don't run.

Example: a mutant with 40 tests selected, of which the third fails: 3 tests run.

## Tests in the report

With `perTest`, `mutation.json` lists the tests, as the report schema's `testFiles` does, and each mutant names the tests that reach it (`coveredBy`) and the test that killed it (`killedBy`).

A mutant that is `Killed` with no failing test (the run crashed, or exited with a non-zero status before or after the tests) has no `killedBy`, and its `statusReason` gives the exit status: `exit status 1, no test failed`.

Example: the mutant `age > 18` of `Calc.isAdult`, reached by `CalcTest.testAdult` and `CalcTest.testChild` and failed by the first, has `"coveredBy": ["CalcTest.testAdult", "CalcTest.testChild"]` and `"killedBy": ["CalcTest.testAdult"]`.
