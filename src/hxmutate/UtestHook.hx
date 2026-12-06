package hxmutate;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.io.File;
#end

/**
	Attaches `rt.UtestAdapter` to utest with no change to the project: `install()` runs as an init
	macro and builds `utest.Runner` with one call added to the end of its constructor. When
	the build has a `Runner` that has what the adapter needs, it also leaves the word `utest` in
	`framework` beside the settings file: that is how the runner finds out that the tests are utest's.
**/
class UtestHook {
	#if macro
	/** Called by the compiler (`--macro hxmutate.UtestHook.install()`) with `-D hxmutate_settings=FILE`. **/
	public static function install():Void {
		if (Context.definedValue("hxmutate_settings") != null)
			Compiler.addGlobalMetadata("utest.Runner", "@:build(hxmutate.UtestHook.build())", false);
	}

	/** What the adapter touches in `Runner`: if one is missing, utest is not known and the build is left as it is. **/
	static final needed = ["iTestFixtures", "fixtures", "onStart", "onTestStart", "onTestComplete", "length"];

	public static function build():Null<Array<Field>> {
		var fields = Context.getBuildFields();
		var settings = Context.definedValue("hxmutate_settings");
		var cls = Context.getLocalClass().get();
		if (settings == null || cls.pack.join(".") != "utest" || cls.name != "Runner")
			return null;
		for (name in needed)
			if (!Lambda.exists(fields, f -> f.name == name))
				return null;
		var hooked = false;
		for (f in fields)
			if (f.name == "new")
				switch f.kind {
					case FFun(fn) if (fn.expr != null):
						var old = fn.expr;
						fn.expr = macro {
							$old;
							hxmutate.rt.UtestAdapter.attach(this);
						};
						hooked = true;
					default:
				}
		if (!hooked)
			return null;
		if (!Guard.mutantRun())
			File.saveContent(Path.directory(settings) + "/" + FRAMEWORK, "utest");
		return fields;
	}
	#end

	/** The file beside the settings file that names the framework. **/
	public static inline var FRAMEWORK = "framework";
}
