# Several builds in one report

hxmutate tests several test builds in one run and gives one report: test programs that cover different parts of one source tree, such as OpenFL's test groups, or the same tests built two ways. This file adds to `hxmutate.md`, `coverage.md` and `lime.md`.

## Several builds

`builds` in `hxmutate.json` takes the place of `hxml` and `lime`: a list of test builds, each an object with a `name` and its own `dir`, `hxml` or `lime`, `run`, `prepare` (see `projects.md`), and `page` with an `hxml` (see `targets.md`). Every other setting is shared.

hxmutate builds each of them once, with the same mutants and the same ids, and runs each mutant against the tests of every build that reaches it. A place that one build doesn't compile (a `#if`, or a file its tests don't import) has its mutants in the others only.

Each build is kept and used again on its own (see Targets in `hxmutate.md`): after an edit to one build's tests, the next run compiles that build only.

Example: from Lime's folder,

```json
{
  "mutate": ["src/lime/**/*.hx"],
  "builds": [
    {"name": "tools", "dir": "tests/tools", "hxml": "test.hxml"},
    {"name": "unit", "dir": "tests/unit", "lime": {"target": "neko", "args": ["-release"]}}
  ]
}
```

mutates `src/lime/tools/ConfigData.hx` in both builds. A mutant there is `Killed` if a test of either build fails with it active.

Example: OpenFL's test groups are a project file each (`tests/geom/project.xml`, `tests/text/project.xml` and thirty more). With one entry per group, `{"name": "geom", "dir": "tests/geom", "lime": {"target": "neko"}}`, a mutant in `src/openfl/geom/Matrix.hx` runs against the tests of `geom` and of every other group that reaches it, and the report has one line for it.

## One status from several builds

A mutant has one status in the report, the first of these that any build gives it: `Killed`, `Timeout`, `Survived`, `NoCoverage`, `Ignored`, `CompileError`.

Example: a mutant is `NoCoverage` in `tools`, and `Survived` in `unit`: it is `Survived`. A mutant inside `#if neko` that one build compiles and no test of it reaches is `NoCoverage`.

## Tests of several builds

With several builds, a test's name starts with its build's name and a colon, in the report and in `tests` patterns: `unit:math.Vector2Test.testAdd`. A pattern with no build name applies to the tests of every build. A pattern may name the build when `builds` has only one, too.

Example: `"tests": ["tools:*", "unit:math.*"]` keeps the `unit` build to its `math` tests and leaves `tools` whole.
