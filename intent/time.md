# Time

Three changes to how long a run takes and what hxmutate says about it. This file adds to `hxmutate.md`, and replaces the rule in Verdicts checked alone in `workers.md` that those runs go one at a time. With more than one worker, it also replaces the rule in `Timeout` in `hxmutate.md` that a run stopped at its limit is run once more with three times that limit.

## Checked alone, a few at a time

The runs that check a verdict alone (see Verdicts checked alone in `workers.md`) still come after all the others. They now go a few at a time instead of one at a time: at most a quarter of `concurrency`, and at least one.

Example: with 16 workers, a run has 22 mutants that loop forever, each stopped after 26 s. Checked 4 at a time, they take about 2 minutes 30 seconds instead of 9 minutes 30 seconds.

## One long try for a timeout

With more than one worker, a run stopped at its limit isn't run again while the other runs go on: every `Timeout` is checked alone at the end anyway. The check alone is one run with three times the limit, rather than one with the limit and then, if that is stopped too, one with three times it. A run that ends in time takes no longer for the longer limit, so only a mutant that never ends saves time: it is stopped twice instead of four times.

With one worker there is no check alone: a run stopped at its limit is run once more with three times the limit, as in `hxmutate.md`.

Example: with 8 workers and a limit of 10 s, a mutant that loops forever was stopped at 10 s and 30 s while the other runs went on, then at 10 s and 30 s alone: 80 s in all. Now it is stopped at 10 s, then at 30 s alone: 40 s. On Feathers UI's layout code, 62 such mutants took about 88 minutes of runs; they would take about 44.

## What the estimate leaves out

The estimate (see Progress in `hxmutate.md`) says what it doesn't count: mutants that time out.

```
hxmutate: about 18 s left, not counting timeouts
```

The summary at the end says how long the timeouts took, when there were any.

Example: `hxmutate: 182 mutants, 81 killed, 21 timeout, 46 survived, 34 no coverage, 0 compile errors (timeouts took 9 min 20 s)`.
