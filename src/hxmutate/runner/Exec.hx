package hxmutate.runner;

import haxe.Timer;
import sys.io.Process;
import sys.thread.Lock;
import sys.thread.Thread;
import hxmutate.Failure;

typedef ExecResult = {
	/** Null when the process was stopped for taking too long. **/
	code:Null<Int>,
	timedOut:Bool,
	stdout:String,
	stderr:String,
	seconds:Float
}

/**
	Runs a process to the end, or stops it after `timeout` seconds. Its output is read on threads
	so a full pipe can't stall it. This needs a target whose threads can wait on a process while
	another thread times out: Neko, not Haxe's interpreter.
**/
class Exec {
	public static function run(cmd:String, args:Array<String>, ?timeout:Float):ExecResult {
		var start = Timer.stamp();
		var p = try new Process(cmd, args) catch (e:Dynamic) throw new Failure('can\'t start $cmd: $e');
		var outputs = new Lock();
		var out = "", err = "";
		Thread.create(() -> {
			try out = p.stdout.readAll().toString() catch (_:Dynamic) {}
			outputs.release();
		});
		Thread.create(() -> {
			try err = p.stderr.readAll().toString() catch (_:Dynamic) {}
			outputs.release();
		});
		var exited = new Lock();
		var code:Null<Int> = null;
		Thread.create(() -> {
			try code = p.exitCode() catch (_:Dynamic) {}
			exited.release();
		});
		var timedOut = false;
		if (timeout == null) {
			exited.wait();
		} else if (!exited.wait(timeout)) {
			timedOut = true;
			try p.kill() catch (_:Dynamic) {}
			exited.wait(10);
		}
		outputs.wait(10);
		outputs.wait(10);
		var seconds = Timer.stamp() - start;
		try p.close() catch (_:Dynamic) {}
		return {
			code: timedOut ? null : code,
			timedOut: timedOut,
			stdout: out,
			stderr: err,
			seconds: seconds
		};
	}
}
