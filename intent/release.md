# Releases

What a released hxmutate is: its version, what the haxelib package holds, and what it runs on. This file adds to `hxmutate.md`.

## Version

`haxelib run hxmutate --version` prints `hxmutate` and the version in `haxelib.json`, and exits with status 0. The same version is in `mutation.json`, as the report schema's `framework`: `{"name": "hxmutate", "version": "0.2.0"}`.

Example: for version 0.2.0, `haxelib run hxmutate --version` prints `hxmutate 0.2.0`.

## The package

The haxelib package is one zip that holds `haxelib.json`, `run.n`, `src/`, `README.md`, `LICENSE` and `CHANGELOG.md`, and nothing else: no tests, no fixtures, no build tools.

Installed from that zip, into a haxelib folder that holds nothing but the package and utest, `haxelib run hxmutate` gives the same report on a project as it does from a checkout of the source.

Example: `haxelib install hxmutate-0.2.0.zip` into an empty haxelib folder, then `haxelib run hxmutate` in a project whose `test.hxml` builds for Neko: the run finishes and writes `reports/mutation.html`.

## No dependencies

hxmutate depends on no other library: `dependencies` in `haxelib.json` is empty. A project that doesn't use utest builds and runs with hxmutate as one that does.

Example: a project whose tests are a `main` that calls `Sys.exit(1)` on failure, with no test library installed at all, is tested with `{"hxml": "test.hxml"}`.

## The changelog

`CHANGELOG.md` has a section for each released version, newest first, with the version and the date. A section says what a user must change, under a heading of its own, when the version changes a field of `hxmutate.json`, an option, an environment variable, how ids are made or the report's format.

Example: the section for the version that makes ids 12 hex digits says, under `Changes you must make`, that ids are no longer numbers and that a saved `HXMUTATE_ACTIVE=17` no longer names a mutant.

## What it runs on

hxmutate runs on Windows, Linux and macOS, with Haxe 4.3 and the Neko that comes with it. hxcpp builds also need a C++ compiler, and JS builds `node` or a browser (see `targets.md`). The README names the versions and the systems each release was tested on.

Example: the README of 0.2.0 says `Tested with Haxe 4.3.7, Neko 2.4.1 and utest 1.13.2, on Windows and Linux`.

## The guides

The package's `README.md` gets a new user from nothing to a first report, and has a worked set-up for each of these, with the `hxmutate.json` to use:

- a library whose `test.hxml` runs from its own `test/` folder;
- Lime's tools tests (`tests/tools/test.hxml` in Lime's repository);
- OpenFL's tests: every folder under `tests/` that runs on Neko without a window, as one run with `builds`.

Each set-up shown was run with the release it ships in.

Example: the README's Lime set-up is `{"dir": "tests/tools", "hxml": "test.hxml", "mutate": ["src/lime/tools/ConfigData.hx"]}`, placed in the root of a Lime checkout.

## What stays the same

From 1.0 on, these change only in a new major version:

- the fields of `hxmutate.json`, the values each takes, and their defaults;
- the command-line options, and `merge`;
- the environment variables `HXMUTATE_WORKER`, `HXMUTATE_ACTIVE` and `HXMUTATE_BROWSER_FLAGS`;
- the mutators' names, and which of them are on unless turned off;
- how ids are made;
- the exit status;
- the line format of `--list`;
- `mutation.json`.

A minor version may add to them: a field, an option, a value, a mutator that is off unless asked for, a field in `mutation.json`. Given the same source, a mutant keeps its id. A fix may remove mutants that should never have been made.

Anything else may change in any version: the lines hxmutate prints, `survivors.txt`, `mutation.html`, the files in `.hxmutate/`, and the environment variables between hxmutate and the test build (`HXMUTATE_COVERAGE`, `HXMUTATE_TESTS`, `HXMUTATE_RESULTS`).

Example: 1.1 can add `hl` to the values of `lime.target`. Renaming `timeoutMS` waits for 2.0, and so does turning StringLiteral on unless turned off.
