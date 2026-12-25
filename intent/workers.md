# Workers and long runs

hxmutate tests several mutants at once, keeps load from changing a verdict, leaves no process behind, and carries on a run that was stopped. This file adds to `hxmutate.md` and `coverage.md`.

## Workers

`concurrency` in `hxmutate.json` is how many mutants are tested at once. The default is half the machine's logical processors, and at least 1. `--concurrency N` on the command line sets it for one run.

The build is made once and shared: workers only run tests.

The report doesn't depend on the number of workers: the same mutants, in the same order, with the same statuses.

Example: on a machine with 32 logical processors, 1662 runs that take 36 minutes one after another take about 3 minutes with the default of 16 workers.

## Telling workers apart

Each test run has the environment variable `HXMUTATE_WORKER` set to its worker's number, from 1 to `concurrency`, so tests that need a file, a folder or a port of their own can take one per worker. The baseline has `HXMUTATE_WORKER=1`.

Example: a test that writes `Sys.getEnv("TEMP") + "/out-" + Sys.getEnv("HXMUTATE_WORKER") + ".txt"` never shares its file with a test running on another worker.

## Tests under load

With more than one worker, hxmutate runs the unmutated tests on every worker at once before it runs any mutant. The slowest of those runs, in place of the baseline, sets the timeouts for runs that share the machine.

When one of those runs fails although the baseline passed, the tests can't all stand the load:

- with `coverageAnalysis` at `"perTest"`, each test that failed is named as unreliable under load (see Verdicts checked alone);
- otherwise, hxmutate halves the workers and tries again, down to 1, and says so: `hxmutate: the tests fail when 16 run at once: using 8 workers`.

A test that the program ends in the middle of, such as by crashing, is a test that failed, here and in the next two sections. A run that hxmutate stops at its limit isn't.

Example: `system.TimerTest.testDelay` passes alone and fails when 16 copies of the tests run at once. The run goes on with 16 workers, and prints `hxmutate: 1 test is unreliable under load: system.TimerTest.testDelay`.

## Kills confirmed

One round under load doesn't find every test that load can make fail. So when it names at least one test as unreliable, hxmutate confirms each `Killed` before it counts: the mutant runs again at once, against only the class of the test that failed.

- If a test fails again, the mutant is `Killed`.
- If none does, the test that failed first is unreliable under load too, and the mutant is checked alone (see Verdicts checked alone).

A mutant whose run failed with no failing test, such as a program that exits with an error after its last test, runs again against the same tests as before.

Copies of a test that share a file or a port fail together, so a confirming run can fail for the same reason as the first run. So before any verdict is checked alone, hxmutate runs each test class with a confirmed kill once more, with no mutant, on every worker at once. A test that fails there is unreliable under load too, and each mutant it killed is checked alone.

When the round names no test, a `Killed` stands as it is: a project whose tests all stand the load takes no longer.

Example: the round names 25 tests, and `media.FadeTest.testFadeOut` isn't one of them. Later that test fails with a mutant active. The mutant runs again against `media.FadeTest` alone and everything passes, so hxmutate prints `hxmutate: 1 more test is unreliable under load: media.FadeTest.testFadeOut` and checks the mutant alone at the end. There it passes: the mutant is `Survived`.

Example: `media.CacheTest.testOldFilesAreCleared` always writes the same two files, and the round doesn't name it. Two mutants run it at the same moment and both fail; their confirming runs overlap and fail again. With no mutant, 16 copies of `media.CacheTest` at once fail in that test too, so both mutants are checked alone. There they pass: both are `Survived`.

## Verdicts checked alone

A verdict that load could have caused is checked before it is reported: the mutant runs again with no other test run on the machine, and the status of that run is the one reported. That goes for:

- every `Timeout`;
- every `Killed` whose failing test is unreliable under load.

These runs come after all the others, a few at a time (see `time.md`). With `perTest`, only the tests in doubt run again (see Only the doubtful tests run again in `time.md`).

When such a run fails, whichever test failed, the mutant runs once more, this time with nothing else running, and the status of that run is the one reported.

Example: with 16 workers, a mutant's run is stopped at its timeout of 5.6 seconds. At the end it runs again alone and passes in 0.4 seconds: the mutant is `Survived`.

Example: `system.LeakTest.testWatcher` always uses the same temporary folder, and the program crashes when two runs use it at once. A mutant's run crashes there, and crashes there again when it is checked with three others beside it. With nothing else running it passes: the mutant is `Survived`.

## No process left behind

When hxmutate stops a test run, at a timeout or because hxmutate itself is stopping, every process that run started is stopped with it: the test program, and anything the tests started.

Example: a test starts a server as a child process and waits for it; a mutant makes the test loop for ever. After the timeout, neither the test program nor the server is running.

## Stopping

On Ctrl-C, hxmutate stops the test runs it has going (see No process left behind), prints how far it got and how to carry on, and exits with status 130 on Linux and macOS; on Windows the exit status is the system's. It writes no report.

```
hxmutate: stopped: 1234 of 3219 mutants have results. Run again to continue, or with --fresh to start over.
```

## Continuing a stopped run

hxmutate saves each mutant's result in `.hxmutate/` as the mutant finishes. When a run didn't finish, for whatever reason (Ctrl-C, a closed terminal, a crash, the power), the next run in the same project continues it: mutants that have a result aren't run again.

That needs everything to be as it was: `hxmutate.json`, the options on the command line that choose mutants or tests, hxmutate's version, and every source file the test build compiles. If anything differs, the next run starts over, and says what differs.

`--fresh` starts over whatever is saved, the build included (see Targets in `hxmutate.md`).

Example: a run of 3219 mutants is stopped after 1234. The next `haxelib run hxmutate` uses the build the stopped run made, runs the baseline, prints `hxmutate: continuing: 1234 of 3219 mutants already have results`, runs the other 1985 and writes the same report an unbroken run would have.

Example: the same, but `src/Calc.hx` was edited in between: `hxmutate: starting over: src/Calc.hx changed since the stopped run`.
