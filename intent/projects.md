# Projects with their own setup

Real test suites often need a step before the build, settings in the environment, or no window. hxmutate stays general: what this file adds works for any project. It adds to `hxmutate.md`, `lime.md` and `builds.md`.

## A step before the build

`prepare` in `hxmutate.json` is a command that hxmutate runs once, in `dir`, before the build. It's for a test build that a script writes, or for files the tests need. When `prepare` exits with a status other than 0, the run stops with an error that shows its output (see Exit status in `hxmutate.md`). With `builds`, each build can have its own `prepare`.

Example: a project's tests are built by a script that writes `tests/geom/test.hxml` and then compiles it. `{"dir": "tests/geom", "prepare": ["haxe", "--run", "MakeHxml"], "hxml": "test.hxml"}` runs the script's first half, and hxmutate builds `test.hxml` as usual.

## The environment

`env` in `hxmutate.json` sets environment variables for the build and for every test run, on top of the environment hxmutate was started in.

Example: `"env": {"SDL_VIDEODRIVER": "dummy"}` lets a Lime test program run with no window, so 16 workers don't open 16 windows.

## A baseline that runs no test

When the baseline passes but the test framework reported no test, hxmutate warns before testing any mutant, and the run goes on. This only applies with a test framework hxmutate knows (see Tests in `coverage.md`). A program judged by its exit status alone gets no warning.

Example: `hxmutate: warning: the tests passed with no mutant active, but no test ran: check that the test program starts its tests`.

## Help

`haxelib run hxmutate --help`, or `-h`, prints each option with one line about it, and exits with status 0.

## Another config file

`--config FILE` reads the configuration from FILE instead of `hxmutate.json`. FILE is relative to the folder hxmutate runs in, and the paths inside it stay relative to that folder, as in `hxmutate.json`. A missing or unreadable FILE is an error, as for `hxmutate.json`, and the message names it.

Each config file keeps its own saved results (see Continuing a stopped run in `workers.md`): a run with one config file never continues, or starts over, a stopped run of another.

Example: a repository has two test suites, `tests/unit` and `tests/tools`. `haxelib run hxmutate --config mutation-unit.json`, then `haxelib run hxmutate --config mutation-tools.json`, run them one after the other from the repository's folder, each with its own `reportDir`. Neither file is copied over `hxmutate.json`, and stopping the second run leaves the first run's results alone.

## Undecided

- A project with many test programs that share one source tree, such as one hxml per program in a folder. It could take one entry in `builds` per program, or a pattern that makes one build per file it matches, such as `"hxml": "tests/*.hxml"`.
