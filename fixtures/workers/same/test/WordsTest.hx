import utest.Assert;

class WordsTest extends utest.Test {
	/** A test of hxmutate asks for a line here when this runs: a class that is not selected must not. **/
	function setupClass() {
		var log = Sys.getEnv("HXMUTATE_FIXTURE_LOG");
		if (log != null && log != "") {
			var out = sys.io.File.append(log);
			out.writeString("WordsTest.setupClass
");
			out.close();
		}
	}

	function testBlank() {
		Assert.isTrue(Words.isBlank(""));
		Assert.isFalse(Words.isBlank("a"));
	}

	function testLonger() {
		Assert.isTrue(Words.longer("abc", "ab"));
		Assert.isFalse(Words.longer("ab", "abc"));
	}
}
