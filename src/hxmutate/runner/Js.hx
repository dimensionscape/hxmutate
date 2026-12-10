package hxmutate.runner;

import hxmutate.Failure;
import hxmutate.runner.Plan.Command;

/**
	JS on Node (`targets.md`). An hxml with `-js FILE` is built once, like a Neko one, and a test
	run is its `--cmd` lines or `node FILE`. The runtime reads the switch and writes its files on
	Node without a library (`rt/Host.hx`).
**/
class Js {
	/** What starts the tests when the hxml has no `--cmd` line. **/
	public static function test(file:String):Command {
		return {program: "node", args: [file]};
	}

	/** Stops the run, saying so, when `node` isn't on the PATH. **/
	public static function needNode(file:String, hxml:String):Void {
		if (Exec.onPath("node", Sys.systemName() == "Windows") == null)
			throw new Failure('$hxml builds JS ($file) and the tests run on Node, and node is not on the PATH');
	}
}
