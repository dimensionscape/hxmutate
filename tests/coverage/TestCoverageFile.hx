package coverage;

import hxmutate.rt.Coverage;
import hxmutate.runner.CoverageFile;
import hxmutate.Manifest.ManifestEntry;
import hxmutate.runner.Reach;
import sys.FileSystem;
import utest.Assert;

/** The coverage file: what `rt/Coverage.hx` writes and `CoverageFile.read` gives back, and how marks become mutants. **/
class TestCoverageFile extends utest.Test {
	static inline var FILE = "bin/coverage-file.txt";

	function testParse() {
		var data = CoverageFile.parse("outside\t5 3\ntest\ta.B.testOne\t0.25\t7 2 7\noutside\t3\ntest\tc.D.testTwo\t1e-05\t\n");
		Assert.same([3, 5], data.outside);
		Assert.equals(2, data.tests.length);
		Assert.equals("a.B.testOne", data.tests[0].name);
		Assert.equals(0.25, data.tests[0].seconds);
		Assert.same([2, 7], data.tests[0].marks);
		Assert.equals("c.D.testTwo", data.tests[1].name);
		Assert.equals(1e-05, data.tests[1].seconds);
		Assert.same([], data.tests[1].marks);
	}

	function testAHalfWrittenLastLineIsLeftOut() {
		var data = CoverageFile.parse("test\tA.t\t0.1\t1 2\ntest\tA.u\t0.2\t3 ");
		Assert.equals(1, data.tests.length);
		Assert.same([], data.outside);
	}

	function testWindowsLineBreaksAndStrayLines() {
		var data = CoverageFile.parse("test\tA.t\t0.1\t1\r\nsomething else\r\noutside\t4\r\n");
		Assert.equals(1, data.tests.length);
		Assert.same([1], data.tests[0].marks);
		Assert.same([4], data.outside);
	}

	function testNoFileIsNull() {
		Assert.isNull(CoverageFile.read("bin/no-such-coverage-file.txt"));
	}

	/** What the runtime writes is what the runner reads. **/
	function testRoundTrip() {
		if (FileSystem.exists(FILE))
			FileSystem.deleteFile(FILE);
		Coverage.open(FILE);
		Coverage.mark(11);
		Coverage.testStart("math.VectorTest.testAdd");
		Coverage.mark(2);
		Coverage.mark(0);
		Coverage.testEnd();
		Coverage.mark(12);
		Coverage.testStart("math.VectorTest.testSub");
		Coverage.mark(0);
		Coverage.testEnd();
		Coverage.close();
		var data = CoverageFile.read(FILE);
		Assert.same([11, 12], data.outside);
		Assert.equals(2, data.tests.length);
		Assert.equals("math.VectorTest.testAdd", data.tests[0].name);
		Assert.same([0, 2], data.tests[0].marks);
		Assert.isTrue(data.tests[0].seconds >= 0);
		Assert.equals("math.VectorTest.testSub", data.tests[1].name);
		Assert.same([0], data.tests[1].marks);
	}

	function entry(id:String, index:Int, excluded = false):ManifestEntry {
		return {
			id: id,
			index: index,
			key: id,
			file: "A.hx",
			mutatorName: "M",
			replacement: "x",
			location: {start: {line: 1, column: 1}, end: {line: 1, column: 2}},
			excluded: excluded
		};
	}

	function testReachedMutantsAreFoundThroughTheirIndex() {
		var mutants = [entry("aaaaaaaaaaaa", 0), entry("bbbbbbbbbbbb", 1), entry("cccccccccccc", 2), entry("dddddddddddd", -1, true)];
		var data = CoverageFile.parse("outside\t2\ntest\tT.t\t0.1\t0\n");
		var ids = Reach.reached(mutants, data);
		Assert.isTrue(ids.exists("aaaaaaaaaaaa"));
		Assert.isFalse(ids.exists("bbbbbbbbbbbb"));
		Assert.isTrue(ids.exists("cccccccccccc"));
		Assert.isFalse(ids.exists("dddddddddddd"));
	}
}
