# Time

Five changes to how long a run takes and what hxmutate says about it. This file adds to `hxmutate.md`, and replaces the rule in Verdicts checked alone in `workers.md` that those runs go one at a time. With more than one worker, it also replaces the rule in `Timeout` in `hxmutate.md` that a run stopped at its limit is run once more with three times that limit.

## Checked alone, a few at a time

The runs that check a verdict alone (see Verdicts checked alone in `workers.md`) still come after all the others. They now go a few at a time instead of one at a time: at most a quarter of `concurrency`, and at least one.

Example: with 16 workers, a run has 22 mutants that loop forever, each stopped after 26 s. Checked 4 at a time, they take about 2 minutes 30 seconds instead of 9 minutes 30 seconds.

## One long try for a timeout

With more than one worker, a run stopped at its limit isn't run again while the other runs go on: every `Timeout` is checked alone at the end anyway. The check alone is one run with three times the limit, rather than one with the limit and then, if that is stopped too, one with three times it. A run that ends in time takes no longer for the longer limit, so only a mutant that never ends saves time: it is stopped twice instead of four times.

With one worker there is no check alone: a run stopped at its limit is run once more with three times the limit, as in `hxmutate.md`.

Example: with 8 workers and a limit of 10 s, a mutant that loops forever was stopped at 10 s and 30 s while the other runs went on, then at 10 s and 30 s alone: 80 s in all. Now it is stopped at 10 s, then at 30 s alone: 40 s. On Feathers UI's layout code, 62 such mutants took about 88 minutes of runs; they would take about 44.

## A time limit for each test

With a test framework hxmutate knows (see Tests in `coverage.md`), a mutant's run is also stopped when one of its tests runs much longer than it did in the baseline. The limit for a test is worked out as the limit for a run is: the test's time in the baseline × `timeoutFactor` + `timeoutMS`, with the same allowance for load, and three times that where a run gets three times its limit (see One long try for a timeout). A run stopped this way is a `Timeout` like any other, and is checked again like any other. The limit for the whole run still holds, for code that runs outside tests.

Example: the tests that reach a mutant take 240 s, and the mutant makes a test of 0.1 s loop forever. The run's limit is 365 s, and 1,095 s when it is checked alone. With a limit for the test, the first run is stopped about 5 s into that test, and the check alone about 15 s into it.

## Only the doubtful tests run again

With `perTest` and more than one worker, load puts one test in doubt, not the whole run: the test that ran out of time, or the test that failed and is unreliable under load. hxmutate sets that test aside and goes on at once with the mutant's other tests.

At the end, only the tests set aside are checked alone. The tests that passed don't run again. If every test set aside passes, the result of the other tests stands.

- When another test kills the mutant, a test set aside because it failed isn't checked: the mutant is `Killed` either way. One that ran out of time still is, because it decides between `Killed` and `Timeout`.
- When three of a mutant's tests have run out of time, its run stops there, because it most likely never ends. The first of the three is checked alone. If it runs out of time again, the mutant is a `Timeout`; if not, the other tests follow.
- Some tests pass only after another test of their class. So before a test is checked on its own, it runs on its own once with no mutant. If it doesn't pass, its whole class runs in its place.
- When no test can be named, such as when the program fails after its last test, every test of the mutant runs again.

Example: the tests that reach a mutant take 47 s, and one of them, `media.FadeTest.testFadeOut`, takes 3 s and is unreliable under load. It fails with the mutant, and the other tests pass. At the end only `testFadeOut` runs again, alone, and passes: the mutant is `Survived` after 3 s instead of 47 s.

## What the estimate leaves out

The estimate (see Progress in `hxmutate.md`) says what it doesn't count: mutants that time out.

```
hxmutate: about 18 s left, not counting timeouts
```

The summary at the end says how long the timeouts took, when there were any.

Example: `hxmutate: 182 mutants, 81 killed, 21 timeout, 46 survived, 34 no coverage, 0 compile errors (timeouts took 9 min 20 s)`.
