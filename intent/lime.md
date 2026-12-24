# Lime and OpenFL projects

hxmutate tests a project that is built from a Lime project file (`project.xml`). This file adds to `hxmutate.md`.

## Project files

In `hxmutate.json`, `lime` takes the place of `hxml`: one of the two is required, and both together are an error.

| Field | Required | Default | Meaning |
| --- | --- | --- | --- |
| `lime.target` | yes | | The Lime target to build and run: `neko`, `html5`, or `windows`, `mac` or `linux` on the machine of that name (see Lime targets) |
| `lime.args` | no | `[]` | More arguments for `lime build`, such as `-release` or `-Dname=value` |
| `lime.project` | no | Lime's own choice | The project file, relative to `dir` |

hxmutate builds once, with `haxelib run lime build TARGET` and the arguments, in `dir`, with every mutant in the build. The project file is used as it is: the user doesn't edit it or add a library to it.

Example: Lime's own unit tests, from Lime's folder: `{"dir": "tests/unit", "lime": {"target": "neko", "args": ["-release"]}, "mutate": ["src/lime/math/**/*.hx"]}` builds `tests/unit/project.xml` once and reports mutants in `src/lime/math/Vector2.hx`.

## Running a Lime build

Each test run starts the application that Lime built, the file `lime display TARGET --output-file` names, in that file's folder, and judges it by its exit status. With `html5`, each test run opens the page in a browser instead (see JS in a browser in `targets.md`). hxmutate doesn't use `lime run` or `lime test`.

`run` in `hxmutate.json` replaces that command, for tests that need a wrapper.

Example: on a Linux machine with no display, `"run": ["xvfb-run", "-a", "bin/neko/bin/TestMain"]` runs each test run under a virtual display.

On Windows and macOS, every test run of a Lime build opens a window, several at a time. Unless `env` sets `SDL_VIDEODRIVER`, `run` is given or the target is `html5`, hxmutate says so once, before the baseline, with how to run without one.

Example: `hxmutate: each test run opens a window. If your tests don't need one (a program that draws with OpenGL does), add "env": {"SDL_VIDEODRIVER": "dummy"} to hxmutate.json`.

## Lime targets

hxmutate supports the Lime targets `neko`, `html5` (see JS in a browser in `targets.md`), and the hxcpp targets `windows`, `mac` and `linux`, each on the machine of that name (see hxcpp in `targets.md`). Any other, `hl` included, is an error that names it and the ones supported. `hl` comes with HashLink (see `targets.md`).

## The project's own build

hxmutate builds into `.hxmutate/build/` and not into the project's own output folder, so the application the user last built is still there, without mutants, after a run.

Example: `tests/unit/bin/neko/bin/TestMain.exe` was built by `lime build neko` before hxmutate ran. After the run it is the same file, and the build with mutants is under `.hxmutate/build/`.
