package hxmutate.runner;

import sys.thread.Lock;
import sys.thread.Mutex;
import sys.thread.Thread;

/**
	Runs jobs on several workers at once (`workers.md`, "Workers"). A job is a number from 0; a worker
	is a number from 1, and each worker takes the next job when it is free. With one worker, or one
	job, everything runs on this thread. The first error a job throws stops the handing out of jobs,
	and is thrown again here once every worker has stopped.
**/
class Pool {
	public static function run(jobs:Int, workers:Int, work:(job:Int, worker:Int) -> Void):Void {
		if (workers > jobs)
			workers = jobs;
		if (workers <= 1) {
			for (job in 0...jobs)
				work(job, 1);
			return;
		}
		var hand = new Mutex();
		var next = 0;
		var error:Null<Dynamic> = null;
		var finished = new Lock();
		function take():Int {
			hand.acquire();
			var job = error == null && next < jobs ? next++ : -1;
			hand.release();
			return job;
		}
		for (w in 1...workers + 1)
			Thread.create(() -> {
				try {
					var job = take();
					while (job >= 0) {
						work(job, w);
						job = take();
					}
				} catch (e:Dynamic) {
					hand.acquire();
					if (error == null)
						error = e;
					hand.release();
				}
				finished.release();
			});
		for (_ in 0...workers)
			finished.wait();
		if (error != null)
			throw error;
	}
}
