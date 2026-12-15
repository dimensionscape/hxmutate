package shard;

import hxmutate.runner.Cli;
import hxmutate.runner.Runner;
import hxmutate.runner.Shard;
import sys.FileSystem;
import utest.Assert;

using StringTools;

/** `--shard K/N` (incremental.md, "Runs in parts"). **/
class TestShard extends FixtureTest {
	static inline var FIXTURE = "shard/parts";

	function start(args:Array<String>):Int {
		out = [];
		err = [];
		return Runner.run("fixtures/" + FIXTURE, Sys.getCwd(), s -> out.push(s), s -> err.push(s), Cli.parse(args));
	}

	/** The ids `--list` prints, with `--shard` when given. **/
	function ids(?part:String):Array<String> {
		var code = start(part == null ? ["--list"] : ["--list", "--shard", part]);
		Assert.equals(0, code);
		return [for (l in out) if (new EReg("^[0-9a-f]{12} ", "").match(l)) l.substr(0, 12)];
	}

	function clean():Void {
		for (f in ["mutation.json", "mutation.html", "mutation-1of2.json", "mutation-2of2.json", "mutation-3of3.json", "survivors.txt", "survivors-1of2.txt", "survivors-2of2.txt"])
			if (FileSystem.exists("fixtures/" + FIXTURE + "/reports/" + f))
				FileSystem.deleteFile("fixtures/" + FIXTURE + "/reports/" + f);
	}

	function setup() {
		clean();
	}

	function testParse() {
		Assert.same({k: 2, n: 8}, Cli.parse(["--shard", "2/8"]).shard);
		Assert.same({k: 1, n: 1}, Cli.parse(["--shard", "1/1"]).shard);
		Assert.isNull(Cli.parse([]).shard);
		for (bad in ["0/8", "9/8", "2/0", "2", "a/b", "1/2/3", "-1/4", "1/ 4", "01/4", "1/"])
			Assert.stringContains("--shard needs a part such as 2/8", Cli.parse(["--shard", bad]).error, bad);
		Assert.stringContains("--shard needs a part such as 2/8", Cli.parse(["--shard"]).error);
		Assert.stringContains("--shard needs a part such as 2/8", Cli.parse(["--shard", "--list"]).error);
	}

	/** The id read as a number, its remainder when divided by N, is K - 1. **/
	function testTakesTheRemainder() {
		// 0x7 = 7, and 0xffffffffffff = 281474976710655 (the largest id).
		Assert.isTrue(Shard.takes("000000000007", {k: 2, n: 2}));
		Assert.isFalse(Shard.takes("000000000007", {k: 1, n: 2}));
		Assert.isTrue(Shard.takes("000000000007", {k: 8, n: 8}));
		Assert.isTrue(Shard.takes("ffffffffffff", {k: 8, n: 8}));
		Assert.isTrue(Shard.takes("ffffffffffff", {k: 1, n: 7}));
		Assert.isTrue(Shard.takes("ffffffffffff", {k: 6, n: 10}));
		Assert.isTrue(Shard.takes("000000000000", {k: 1, n: 5}));
		Assert.isTrue(Shard.takes("0000000000ff", {k: 1, n: 1}));
	}

	/** Every id, in any number of parts, is in exactly one. **/
	function testPartsOfAnyIdsAreDisjointAndComplete() {
		var seed = 12345;
		var sample = ["000000000000", "ffffffffffff"];
		for (i in 0...300) {
			var id = "";
			for (_ in 0...12) {
				seed = (seed * 1103515245 + 12345) & 0x3fffffff;
				id += "0123456789abcdef".charAt((seed >> 8) & 15);
			}
			sample.push(id);
		}
		for (n in 1...13)
			for (id in sample) {
				var taken = [for (k in 1...n + 1) if (Shard.takes(id, {k: k, n: n})) k];
				Assert.equals(1, taken.length, '$id in $n parts');
			}
	}

	/** The key test: the parts together are every mutant, each once. **/
	function testPartsTogetherAreEveryMutantOnce() {
		var all = ids();
		Assert.equals(8, all.length);
		for (n in [1, 2, 3, 5, 8]) {
			var seen = new Map<String, Int>();
			var count = 0;
			for (k in 1...n + 1)
				for (id in ids('$k/$n')) {
					seen.set(id, (seen.exists(id) ? seen.get(id) : 0) + 1);
					count++;
				}
			Assert.equals(all.length, count, 'the parts of $n');
			for (id in all)
				Assert.equals(1, seen.get(id), '$id in $n parts');
		}
	}

	function testListOfAPartCountsItsOwnMutants() {
		var mine = ids("2/3");
		Assert.equals(mine.length + (mine.length == 1 ? " mutant" : " mutants") + " in " + (mine.length == 0 ? 0 : 1) + (mine.length == 0 ? " files" : " file"), out[out.length - 1]);
	}

	/**
		A part builds, runs the baseline and its own mutants, and writes `mutation-KofN.json` and no `mutation.html`.
		`thresholds.break` is 100 in the fixture and `weak` survives, which would be exit status 1 for a whole run.
	**/
	function testPartWritesItsOwnReport() {
		var wanted = [for (p in ["1/2", "2/2"]) p => ids(p)];
		// The same run as a whole is below thresholds.break.
		Assert.equals(1, start([]));
		clean();
		var got = new Map<String, Array<String>>();
		for (k in 1...3) {
			Assert.equals(0, start(["--shard", '$k/2']), 'part $k');
			Assert.same([], err);
			var dir = "fixtures/" + FIXTURE + "/reports/";
			Assert.isTrue(FileSystem.exists(dir + 'mutation-${k}of2.json'));
			Assert.isFalse(FileSystem.exists(dir + "mutation.html"));
			Assert.isFalse(FileSystem.exists(dir + "mutation.json"));
			Assert.isFalse(FileSystem.exists(dir + "survivors.txt"));
			// The survivors list of this part's mutants only.
			var list = sys.io.File.getContent(dir + 'survivors-${k}of2.txt');
			for (id in wanted.get((3 - k) + "/2"))
				Assert.equals(-1, list.indexOf(" " + id + " "), 'part $k lists $id of the other part');
			Assert.isTrue(list.indexOf("to look at") > 0);
			Assert.equals("report: reports/mutation-" + k + "of2.json", out[out.length - 1]);
			Assert.equals("hxmutate: part " + k + " of 2: " + wanted.get(k + "/2").length + " of 8 mutants", out.filter(l -> l.startsWith("hxmutate: part "))[0]);
			var r = haxe.Json.parse(sys.io.File.getContent(dir + "mutation-" + k + "of2.json"));
			got.set('$k/2', []);
			var mutants:Array<Dynamic> = Reflect.field(r.files, "src/Calc.hx").mutants;
			for (m in mutants)
				got.get('$k/2').push(m.id);
			Assert.isFalse(FileSystem.exists("fixtures/" + FIXTURE + "/.hxmutate"));
		}
		for (p in wanted.keys())
			Assert.same(wanted.get(p), got.get(p), p);
	}

	/** A part with no mutants still builds, runs the baseline and writes an empty report. **/
	function testPartWithNoMutants() {
		var n = 50, empty = -1;
		var all = ids();
		for (k in 1...n + 1)
			if (Lambda.count(all, id -> Shard.takes(id, {k: k, n: n})) == 0) {
				empty = k;
				break;
			}
		Assert.isTrue(empty > 0);
		Assert.equals(0, start(["--shard", '$empty/$n']));
		Assert.same([], err);
		Assert.isTrue(FileSystem.exists("fixtures/" + FIXTURE + '/reports/mutation-${empty}of$n.json'));
		FileSystem.deleteFile("fixtures/" + FIXTURE + '/reports/mutation-${empty}of$n.json');
	}

	function teardown() {
		clean();
	}
}
