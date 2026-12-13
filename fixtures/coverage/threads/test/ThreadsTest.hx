import sys.thread.Lock;
import sys.thread.Thread;
import utest.Assert;

/** Tests that start threads: every thread reaches the same mutants at once. **/
class ThreadsTest extends utest.Test {
	static inline var THREADS = 8;

	function testSeveralThreadsCallTheSameCode() {
		var done = new Lock();
		var sums = [for (_ in 0...THREADS) 0];
		for (t in 0...THREADS)
			Thread.create(() -> {
				for (round in 0...40)
					sums[t] += Mix.all(round, t);
				done.release();
			});
		for (_ in 0...THREADS)
			Assert.isTrue(done.wait(20), "a thread did not finish");
		for (t in 0...THREADS) {
			var expected = 0;
			for (round in 0...40)
				expected += Mix.all(round, t);
			Assert.equals(expected, sums[t]);
		}
	}

	function testAThreadStartedByATestMayOutliveIt() {
		var started = new Lock();
		Thread.create(() -> {
			started.release();
			for (_ in 0...200)
				Mix.all(1, 2);
		});
		Assert.isTrue(started.wait(20));
		Assert.isTrue(Mix.all(3, 1) > 0);
	}
}
