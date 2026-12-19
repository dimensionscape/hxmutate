package hxmutate;

import haxe.Json;
import sys.io.File;

/**
	The settings file: the runner writes it, the mutator reads it. Its path is `-D hxmutate_settings=FILE`
	on the compiler's command line. See `docs/formats.md`.
**/
typedef MutatorSettingsData = {
	/** The project folder, absolute, with forward slashes. **/
	root:String,
	/** Glob patterns for the files to mutate, relative to `root`. **/
	mutate:Array<String>,
	/** Where the mutator writes the manifest (see `Manifest`). **/
	manifest:String,
	/** Keys of the mutants to leave out (they don't type-check). **/
	exclude:Array<String>,
	/** Mutators left out of the build, by name (`mutator.excludedMutations`); none when absent. **/
	?excludedMutators:Array<String>,
	/** Mutators that are off unless asked for, asked for (`mutator.includedMutations`); none when absent. **/
	?includedMutators:Array<String>,
	/** Where the mutator writes the files the compiler read (`Reads`), for a build that is kept; none when absent. **/
	?reads:String
}

class MutatorSettings {
	public static function write(path:String, data:MutatorSettingsData):Void {
		File.saveContent(path, Json.stringify(data));
	}

	public static function read(path:String):MutatorSettingsData {
		return Json.parse(File.getContent(path));
	}
}
