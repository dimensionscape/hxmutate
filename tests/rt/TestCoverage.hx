package rt;

import hxmutate.rt.Active;
import hxmutate.rt.Coverage;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/** What the runtime writes: tests and marks outside tests. `coverage/TestCoverageFile.hx` reads the same file back. **/
class TestCoverage extends utest.Test {
	static inline var FILE = "bin/rt-coverage.txt";

	function record(use:Void->Void, ?ids:String):Array<String> {
		if (FileSystem.exists(FILE))
			FileSystem.deleteFile(FILE);
		Coverage.open(FILE, ids);
		use();
		Coverage.close();
		var lines = File.getContent(FILE).split("\n");
		Assert.equals("", lines.pop());
		return lines;
	}

	function testMarksOfATestAreOneLine() {
		var lines = record(() -> {
			Coverage.testStart("a.B.testOne");
			Coverage.mark(7);
			Coverage.mark(2);
			Coverage.mark(7);
			Coverage.testEnd();
		});
		Assert.equals(1, lines.length);
		var f = lines[0].split("\t");
		Assert.equals(4, f.length);
		Assert.equals("test", f[0]);
		Assert.equals("a.B.testOne", f[1]);
		Assert.isTrue(Std.parseFloat(f[2]) >= 0);
		Assert.equals("7 2", f[3]);
	}

	function testMarksOutsideATestGoToTheirOwnLines() {
		var lines = record(() -> {
			Coverage.mark(4);
			Coverage.mark(4);
			Coverage.testStart("T.t");
			Coverage.mark(1);
			Coverage.testEnd();
			Coverage.mark(5);
		});
		Assert.same(["outside\t4", "test\tT.t", "outside\t5"], [lines[0], lines[1].split("\t").slice(0, 2).join("\t"), lines[2]]);
		Assert.equals(3, lines.length);
	}

	function testEachTestStartsEmpty() {
		var lines = record(() -> {
			Coverage.testStart("T.one");
			Coverage.mark(1);
			Coverage.testEnd();
			Coverage.testStart("T.two");
			Coverage.mark(1);
			Coverage.mark(2);
			Coverage.testEnd();
			Coverage.testEnd();
		});
		Assert.equals(2, lines.length);
		Assert.equals("1", lines[0].split("\t")[3]);
		Assert.equals("1 2", lines[1].split("\t")[3]);
	}

	function testATestThatNeverEndedIsEndedByTheNextOne() {
		var lines = record(() -> {
			Coverage.testStart("T.one");
			Coverage.mark(3);
			Coverage.testStart("T.two");
			Coverage.testEnd();
		});
		Assert.equals(2, lines.length);
		Assert.equals("T.one", lines[0].split("\t")[1]);
		Assert.equals("3", lines[0].split("\t")[3]);
	}

	function testANameStaysOneField() {
		var lines = record(() -> {
			Coverage.testStart("a\tb\nc");
			Coverage.testEnd();
		});
		Assert.equals(1, lines.length);
		Assert.equals("a b c", lines[0].split("\t")[1]);
	}

	function testActiveMarksWhileRecording() {
		var lines = record(() -> {
			Coverage.testStart("T.t");
			Active.is(9);
			Active.is(3);
			Coverage.testEnd();
		});
		Assert.equals("9 3", lines[0].split("\t")[3]);
	}

	/** With the build's table of mutants every index has a slot: same lines as with none. **/
	function testMarksOfIndicesTheTableKnowsKeepTheirOrder() {
		var lines = record(() -> {
			Coverage.mark(70);
			Coverage.mark(70);
			Coverage.testStart("T.one");
			Coverage.mark(900);
			Coverage.mark(70);
			Coverage.mark(20);
			Coverage.mark(900);
			Coverage.mark(5);
			Coverage.testEnd();
			Coverage.testStart("T.two");
			Coverage.mark(20);
			Coverage.testEnd();
			Coverage.mark(20);
			Coverage.mark(20);
		}, "a=70,b=20,c=900");
		Assert.equals("outside	70", lines[0]);
		Assert.equals("900 70 20 5", lines[1].split("	")[3]);
		Assert.equals("20", lines[2].split("	")[3]);
		Assert.equals("outside	20", lines[3]);
		Assert.equals(4, lines.length);
	}

	#if neko
	/** Threads that mark the same indices at once, as the tests of a project that starts threads do (Neko throws `$ablit` when threads grow an array together). **/
	function testThreadsMarkTogether() {
		var count = 3000;
		var ids = [for (i in 0...count) "m" + i + "=" + (i * 7919 + 13)].join(",");
		var threads = 6;
		var lines = record(() -> {
			var done = new sys.thread.Lock();
			Coverage.testStart("T.threads");
			for (t in 0...threads)
				sys.thread.Thread.create(() -> {
					for (round in 0...2)
						for (i in 0...count)
							Active.is(((i + t * 500) % count) * 7919 + 13);
					done.release();
				});
			for (_ in 0...threads)
				Assert.isTrue(done.wait(60));
			Coverage.testEnd();
		}, ids);
		Assert.equals(1, lines.length);
		var marks = [for (m in lines[0].split("	")[3].split(" ")) Std.parseInt(m)];
		marks.sort((a, b) -> a - b);
		Assert.same([for (i in 0...count) i * 7919 + 13], marks);
	}
	#end

	function testNothingIsWrittenWhenNotRecording() {
		Assert.notEquals(true, Coverage.recording);
		Coverage.testStart("T.t");
		Coverage.mark(1);
		Coverage.testEnd();
		Assert.notEquals(true, Coverage.recording);
	}
}
