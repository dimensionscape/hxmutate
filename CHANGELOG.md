# Changelog

## 0.2.0 - 2026-12-04

### Changes you must make

- Ids are no longer numbers: each is 12 hex digits (see the Ids section of the intent). A saved `HXMUTATE_ACTIVE=17` no longer names a mutant; run `haxelib run hxmutate --list` for the ids of this build.
- The report's `mutation.json` has a new `framework` field, `{"name": "hxmutate", "version": "0.2.0"}`. A tool that rejects fields it doesn't know must accept it.

### Added

- `haxelib run hxmutate --version` prints `hxmutate 0.2.0`.
- `haxelib run hxmutate --list` prints one line per mutant and the count, without running the tests; `--mutate PATTERN` (repeatable) replaces `mutate` for one run.
- `hxmutate.json` fields `dir` (the folder the build and the tests run in), `run` (the command for one test run) and `dryRunTimeoutMinutes` (the longest the baseline may take; default 5).
- The test build is checked mutant by mutant: a mutant that does not type-check is reported as `CompileError` with the compiler's message, and the other mutants still run.
- On Windows, a `haxe.cmd` or `haxe.bat` on the PATH is used, as the shell uses it.

### Changed

- ConditionalExpression and BooleanLiteral give no mutant for the `true` of a loop (`while (true)`), which made the function fail to compile.
- ConditionalExpression gives no mutant for a literal condition (`if (true)`), whose replacement was the original code, and none for a condition that assigns a variable.
- LogicalOperator gives no mutant when its right operand assigns a variable.
- Code inside string interpolation (`'${...}'`) is not mutated: the intent lists it as an exception.

### Fixed

- A mutant whose compile error the compiler reports at another place no longer stops the run.
- A `while (true)` loop that returns from inside no longer stops the run with "Missing return".

### Package

- The haxelib package holds `haxelib.json`, `run.n`, `src/`, `README.md`, `LICENSE` and `CHANGELOG.md`, and nothing else. It has no dependencies.
