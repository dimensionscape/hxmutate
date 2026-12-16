# More targets

hxmutate builds once and runs the tests on hxcpp and on JS, on Node or in a browser, as it does on Neko. HashLink is planned and not built yet. This file adds to the Targets section of `hxmutate.md`, to `lime.md` and to `builds.md`.

hxcpp and JS came before HashLink (the owner, thread 1ed2fefc9e02).

## hxcpp

| The hxml has | The build | Each test run |
| --- | --- | --- |
| `-cpp DIR` or `--cpp DIR` | once, by `haxe` with the hxml without its `--cmd` lines: Haxe, then the C++ compiler | the hxml's `--cmd` lines in order, or the program hxcpp built in `DIR` when it has none |

For a Lime project, `lime.target` may be `windows`, `mac` or `linux`, on the machine of that name.

Example: `test.hxml` has `-cpp bin/cpp`, `-main TestMain` and no `--cmd`. hxmutate builds once and runs `bin/cpp/TestMain.exe` on Windows, `bin/cpp/TestMain` elsewhere, once for the baseline and once for each mutant a test reaches.

## C++ that doesn't compile

A mutant that Haxe accepts and the C++ compiler rejects must never stop the other mutants from running. Every mutant of the Haxe file whose C++ fails is `CompileError`, with the C++ compiler's first message for that file as its `statusReason`, and the build is tried again without them.

C++ that still fails with no mutant in the build is the project's own error (see Exit status in `hxmutate.md`).

A C++ build that prints nothing for 30 seconds after a compiler error is stopped and counted as failed, with the errors it printed. So a build tool that hangs after an error, as some do on a parallel cold build, doesn't hang the run.

Example: a mutant in `src/Buffer.hx` compares two `cpp.Pointer` values in a way MSVC rejects with `error C2676`. The mutants of `src/Buffer.hx` are `CompileError` with that message, and every other file's mutants run.

## Building again

A second run compiles only the C++ that changed: a mutant's code in the build is the same from one run to the next unless its own function changed.

Example: a project of 400 classes was built by one run. One function in `src/Calc.hx` is edited, and hxmutate runs again. The C++ compiler compiles the file for `Calc` and the files that depend on what changed in it, and not the other classes.

## JS on Node

| The hxml has | The build | Each test run |
| --- | --- | --- |
| `-js FILE` or `--js FILE` | once, by `haxe` with the hxml without its `--cmd` lines | the hxml's `--cmd` lines in order, or `node FILE` when it has none |

The switch (`HXMUTATE_ACTIVE`) and the coverage files reach the test build as they do on Neko. The project's hxml needs no extra library for that: hxmutate's runtime reads the environment and writes files on Node without `hxnodejs`.

`node` must be on the `PATH`. Without it, a JS build is an error that says so.

Example: `test.hxml` has `-lib utest`, `-js bin/test.js` and `--cmd node bin/test.js`. hxmutate builds once and runs `node bin/test.js` once for the baseline and once for each mutant a test reaches. Per-test selection and `survivors.txt` work as they do on Neko.

## JS in a browser

Code that only runs in a browser, such as Lime's HTML5 back end, is tested in a headless browser.

- **The browser** is Chrome or Edge, whichever is found on the machine, or the program `browser` in `hxmutate.json` names.
- **The switch:** hxmutate serves the build's folder on a local port and opens the page with the mutant's id in its address (`index.html?hxmutate=ID`). In a browser, the runtime reads the switch there instead of from the environment.
- **The result:** a page has no exit status, so the test framework's adapter sends hxmutate each test's result and the end of the run. A run fails when a test fails or the page reports an uncaught error. A run that hasn't reported its end by its time limit is `Timeout`. Coverage comes back the same way.
- **A test framework is required:** a browser build needs one hxmutate knows (see Tests in `coverage.md`). Without one, it's an error.

For a Lime project, `lime.target` may be `html5`: it's built once by `lime build html5`, and its output folder is served.

A plain `-js` hxml asks for a browser with `page` in `hxmutate.json`: the HTML page to open, relative to `dir` (the owner, thread 29a98bcec799). The page loads the compiled file, which must be in the page's folder, since that folder is all hxmutate serves. Without `page`, a `-js` build runs on Node. With `builds`, `page` goes in each build, next to its `hxml`. `page` is an error with `lime` or `run`, with an hxml that has no `-js` line or has `--cmd` lines, and when the `-js` file is outside the page's folder.

Example: `{"hxml": "test.hxml", "page": "bin/index.html"}`, with `-js bin/test.js` in `test.hxml` and `<script src="test.js"></script>` in `bin/index.html`. hxmutate builds once, serves `bin/`, and opens the page for each run.

Example: from Lime's folder, `{"dir": "tests/unit", "lime": {"target": "html5"}, "mutate": ["src/lime/_internal/backend/html5/**/*.hx"]}` builds once. For each mutant it opens `index.html?hxmutate=ID` in headless Chrome. The HTML5 back end, which a Neko build never compiles, gets a status for each of its mutants.

## HashLink

Not built yet. It comes after hxcpp and JS, which are.

| The hxml has | The build | Each test run |
| --- | --- | --- |
| `-hl FILE.hl` or `--hl FILE.hl` | once, by `haxe` with the hxml without its `--cmd` lines | the hxml's `--cmd` lines in order, or `hl FILE.hl` when it has none |

For a Lime project, `lime.target` may be `hl`. `-hl FILE.c` (HashLink/C) is an error that names it.

## Targets in one report

With `builds` (see `builds.md`), the same tests built for two targets are two builds. A place that only one target compiles (`#if cpp`, `#if js`) has its mutants in that build only. A mutant both builds compile is `Killed` if either build's tests fail with it active.

Example: `builds` has `unit-neko` (`lime.target` `neko`) and `unit-html5` (`lime.target` `html5`) on the same `project.xml`. A mutant inside `#if js … #end` is listed once, with the status the `unit-html5` build gives it.
