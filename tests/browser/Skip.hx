package browser;

import hxmutate.Failure;
import hxmutate.runner.Browser;
import utest.Assert;

/**
	Whether a browser is installed here. Where none is, a test says so loudly and does not run; with
	`HXMUTATE_REQUIRE_BROWSER=1` (CI sets it, where Chrome is installed) a missing browser fails the check instead.
**/
class Skip {
	/** The reason no browser can be used, or null when one can. **/
	public static function reason():Null<String> {
		try {
			Browser.find(null);
			return null;
		} catch (f:Failure) {
			return f.message;
		}
	}

	/** True when the test can go on. **/
	public static function haveBrowser():Bool {
		var why = reason();
		if (why == null)
			return true;
		if (Sys.getEnv("HXMUTATE_REQUIRE_BROWSER") == "1")
			Assert.fail("A browser is required (HXMUTATE_REQUIRE_BROWSER=1) and " + why);
		else {
			Sys.println("*** SKIPPED: runs in a browser were NOT tested here: " + why + " (set HXMUTATE_REQUIRE_BROWSER=1 to make this an error)");
			Assert.pass("skipped: " + why);
		}
		return false;
	}
}
