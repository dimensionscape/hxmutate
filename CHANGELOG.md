# Changelog

## 0.2.0 - 2026-12-05

First release on haxelib.

### Changes you must make

Only if you used 0.1.0 from source:

- Mutant ids are now 12 hex digits instead of numbers, so an old `HXMUTATE_ACTIVE=17` won't match anything. `haxelib run hxmutate --list` shows the new ids.
- `mutation.json` has a new `framework` field. If something that reads the report rejects unknown fields, it needs to allow this one.

### Added

- `--version`, `--list` and `--mutate`.
- `dir`, `run` and `dryRunTimeoutMinutes` in `hxmutate.json`.
- Neko test builds. An hxml with `-neko` is compiled once with every mutant in it, which is much faster than `--interp`.
- Mutants that don't compile are reported as `CompileError` instead of stopping the run.
- An estimate of how long the run will take, and a count of matched files that the test build never compiles.
- On Windows, `haxe.cmd` and `haxe.bat` shims work.

### Changed

- A timeout gets a second try at three times the limit before it counts, so a busy machine doesn't turn survivors into timeouts.
- Fewer pointless mutants: none for `while (true)`, for conditions that are already `true` or `false`, for code that assigns a variable inside a condition or after `&&` or `||`, and none inside string interpolation.

### Fixed

- A compile error that the compiler reports away from the mutant no longer stops the run.
- A `while (true)` loop that returns from inside no longer breaks the build with "Missing return".
