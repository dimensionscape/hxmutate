# Time

Two changes to how long a run takes and what hxmutate says about it. This file adds to `hxmutate.md`, and replaces the rule in Verdicts checked alone in `workers.md` that those runs go one at a time.

## Checked alone, a few at a time

The runs that check a verdict alone (see Verdicts checked alone in `workers.md`) still come after all the others. They now go a few at a time instead of one at a time: at most a quarter of `concurrency`, and at least one.

Example: with 16 workers, a run has 22 mutants that loop forever, each stopped after 26 s. Checked 4 at a time, they take about 2 minutes 30 seconds instead of 9 minutes 30 seconds.

## What the estimate leaves out

The line before the first mutant says what its estimate doesn't count: the build, and mutants that time out.

```
hxmutate: 1053 mutants to run, about 18 s, not counting the C++ build or timeouts
```

The summary at the end says how long the timeouts took, when there were any.

Example: `hxmutate: 182 mutants, 81 killed, 21 timeout, 46 survived, 34 no coverage, 0 compile errors (timeouts took 9 min 20 s)`.
