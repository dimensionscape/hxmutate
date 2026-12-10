import utest.Assert;

class WordsTest extends utest.Test {
	function setupClass() {
		Log.add("WordsTest");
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
