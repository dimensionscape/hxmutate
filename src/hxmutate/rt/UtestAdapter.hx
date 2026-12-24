package hxmutate.rt;

import utest.Runner;
import utest.TestFixture;

/**
	hxmutate's hold on utest, with no change to the project's tests. `UtestHook` adds one call to
	the end of `utest.Runner`'s constructor: `attach`. A test is `pack.Class.method`.

	- Around each test it calls `Coverage.testStart` and `testEnd`, so what a test reaches is told
	  from what runs between tests.
	- With `HXMUTATE_TESTS`, it keeps only the tests the file's patterns pick (see `TestPick`),
	  before the first runs: a class with none is skipped whole, `setupClass` included. A class
	  that a kept class depends on (`@:depends`) is kept with all its tests.
	- With `HXMUTATE_RESULTS`, it appends a line to that file for each test that finished
	  (`test<TAB>NAME<TAB>pass` or `fail`, and the seconds it took) and, when the run starts, one for each class with
	  dependencies (`depends<TAB>CLASS<TAB>DEPENDENCY...`).
	- On JS a failing test also sets the exit status to 1 (`Host.failed`): utest's report ends the
	  program with its own status, and a run with no report would end with 0. In a browser, which has no
	  exit status, the end of the run is told to hxmutate's server (`Host.finish`).
	- With a mutant active (`HXMUTATE_ACTIVE`, other than `Env.NO_MUTANT`), the run ends with status 1 after the first test
	  that fails, once its `fail` line is written. The baseline never stops early.

	It uses utest's `Runner` internals (`iTestFixtures`, `fixtures`): `UtestHook` checks that they
	are there, and without them there is no adapter and the run is `"all"`.

	Compiled into the user's tests: `Sys`, files, arrays and strings, which here are `Host` and
	`Appender` (`docs/formats.md`).
**/
@:access(utest.Runner)
@:access(utest.TestFixture)
class UtestAdapter {
	static var results:Null<Appender>;

	public static function attach(r:Runner):Void {
		if (!Host.available())
			return;
		var patterns:Null<Array<String>> = null;
		var tests = Host.getEnv(Env.TESTS);
		if (tests != null && tests != "")
			patterns = readLines(tests);
		var out = Host.getEnv(Env.RESULTS);
		if (out != null && out != "")
			results = new Appender(out);
		var active = Host.getEnv(Env.ACTIVE);
		var mutantActive = active != null && active != "" && active != Env.NO_MUTANT;
		r.onStart.add(_ -> start(r, patterns));
		// A page has no exit status: in a browser the end of the run is told to hxmutate's server (elsewhere this does nothing).
		r.onComplete.add(_ -> Host.finish());
		// `start` names the test that began, so a run stopped for taking too long can say which one it was in.
		var began = 0.0;
		r.onTestStart.add(h -> {
			write("start	" + nameOf(h.fixture));
			began = Host.time();
			Coverage.testStart(nameOf(h.fixture));
		});
		r.onTestComplete.add(h -> {
			Coverage.testEnd();
			var failed = false;
			for (a in h.results)
				switch a {
					case Success(_), Warning(_), Ignore(_):
					default: failed = true;
				}
			write("test\t" + nameOf(h.fixture) + "\t" + (failed ? "fail" : "pass") + "\t" + (Host.time() - began));
			if (failed)
				Host.failed();
			// With a mutant active, the first failure kills it: the rest need not run.
			if (failed && mutantActive)
				Host.exit(1);
		});
	}

	static function nameOf(f:TestFixture):String {
		return Type.getClassName(Type.getClass(f.target)) + "." + f.method;
	}

	static function write(line:String):Void {
		if (results == null)
			return;
		results.write(line + "\n");
	}

	static function readLines(path:String):Array<String> {
		var lines = [];
		for (l in Host.readText(path).split("\n")) {
			var line = StringTools.trim(l);
			if (line != "")
				lines.push(line);
		}
		return lines;
	}

	static function start(r:Runner, patterns:Null<Array<String>>):Void {
		for (cls in r.iTestFixtures.keys()) {
			var deps = r.iTestFixtures.get(cls).dependencies;
			if (deps.length > 0)
				write("depends\t" + cls + "\t" + deps.join("\t"));
		}
		if (patterns != null)
			select(r, patterns);
	}

	/** Takes out what the patterns don't pick: its tests, its classes, and the same from the runner's list of fixtures. **/
	static function select(r:Runner, patterns:Array<String>):Void {
		var picked:Array<String> = [];
		var whole:Array<String> = [];
		var pick = new TestPick(patterns);
		for (cls in r.iTestFixtures.keys()) {
			var data = r.iTestFixtures.get(cls);
			var keep = [for (f in data.fixtures) if (pick.has(nameOf(f))) f];
			if (keep.length > 0) {
				picked.push(cls);
				data.fixtures = keep;
			}
		}
		var todo = picked.copy();
		while (todo.length > 0) {
			var data = r.iTestFixtures.get(todo.pop());
			for (dep in data.dependencies)
				if (picked.indexOf(dep) < 0 && whole.indexOf(dep) < 0 && r.iTestFixtures.exists(dep)) {
					whole.push(dep);
					todo.push(dep);
				}
		}
		var kept:Array<TestFixture> = [];
		for (cls in [for (k in r.iTestFixtures.keys()) k]) {
			if (picked.indexOf(cls) < 0 && whole.indexOf(cls) < 0)
				r.iTestFixtures.remove(cls);
			else
				kept = kept.concat(r.iTestFixtures.get(cls).fixtures);
		}
		var i = r.fixtures.length;
		while (i-- > 0) {
			var f = r.fixtures[i];
			if (f.isITest ? kept.indexOf(f) < 0 : !pick.has(nameOf(f)))
				r.fixtures.splice(i, 1);
		}
		Reflect.setField(r, "length", r.fixtures.length);
	}
}
