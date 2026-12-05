# Changelog

## 0.2.0 - 2026-12-04

### Changes you must make

- Ids are no longer numbers: each is 12 hex digits (see "Outcomes and the score" in the README). A saved `HXMUTATE_ACTIVE=17` no longer names a mutant; run `haxelib run hxmutate --list` for the ids of this build.
- The report's `mutation.json` has a new `framework` field, `{"name": "hxmutate", "version": "0.2.0"}`. A tool that rejects fields it doesn't know must accept it.

### Added

- `haxelib run hxmutate --version` prints `hxmutate 0.2.0`.
- `haxelib run hxmutate --list` prints the mutants without running any test and without writing a report: one line per mutant, `ID FILE:LINE:COLUMN MUTATOR ORIGINAL -> REPLACEMENT` (with ` CompileError` at the end when the mutant doesn't type-check), then the count, as `2 mutants in 1 file`. It exits with 0; when `mutate` matches no mutants it stops with the nothing-to-mutate error and status 2, as a run does.
- `--mutate PATTERN`, any number of times, replaces `mutate` from `hxmutate.json` for one run, with `--list` or without. An option hxmutate doesn't know, or `--mutate` without a pattern, is an error with status 2.
- `hxmutate.json` fields `dir` (the folder the build and the tests run in), `run` (the command for one test run) and `dryRunTimeoutMinutes` (the longest the baseline may take; default 5).
- Neko test builds: an hxml with `-neko FILE` is compiled once, with every mutant, and each test run is its `--cmd` lines (or `neko FILE`); `--interp` still compiles on every run. The hxml's included files are read. Any other target, `--next`, `--each` and `--connect` stop the run with an error that names the line of the hxml.
- After the baseline, a line says how many test runs there will be and about how long they take.
- A summary line says how many files `mutate` matches that the test build doesn't compile.
- The test build is checked mutant by mutant: a mutant that does not type-check is reported as `CompileError` with the compiler's message, and the other mutants still run.
- On Windows, a `haxe.cmd` or `haxe.bat` on the PATH is used, as the shell uses it.

### Changed

- A `Timeout` is confirmed by a second run at three times the limit. A mutant whose second run ends in time gets `Killed` or `Survived` from that run's exit status, so a busy machine no longer turns a survivor into a detected mutant.
- ConditionalExpression and BooleanLiteral give no mutant for the `true` of a loop (`while (true)`), which made the function fail to compile.
- ConditionalExpression gives no mutant for a literal condition (`if (true)`), whose replacement was the original code, and none for a condition that assigns a variable.
- LogicalOperator gives no mutant when its right operand assigns a variable.
- Code inside string interpolation (`'${...}'`) is not mutated: the intent lists it as an exception.

### Fixed

- A mutant whose compile error the compiler reports at another place no longer stops the run.
- A `while (true)` loop that returns from inside no longer stops the run with "Missing return".

### Package

- The haxelib package holds `haxelib.json`, `run.n`, `src/`, `README.md`, `LICENSE` and `CHANGELOG.md`, and nothing else. It has no dependencies.
