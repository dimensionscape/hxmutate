package rt;

import hxmutate.rt.Active;
import utest.Assert;

class TestActive extends utest.Test {
	function testNoMutantIsActiveWithoutTheVariable() {
		// HXMUTATE_ACTIVE is unset or empty here, and this build holds no mutants.
		Assert.isFalse(Active.is(0));
		Assert.isFalse(Active.is(1));
	}

	function testTheTableMapsIdsToIndices() {
		var table = "b35f972822f6=0,26dc4aea9409=1,0123456789ab=12";
		Assert.equals(0, Active.lookup(table, "b35f972822f6"));
		Assert.equals(1, Active.lookup(table, "26dc4aea9409"));
		Assert.equals(12, Active.lookup(table, "0123456789ab"));
	}

	function testAnIdThatIsNotInTheTableIsNoMutant() {
		var table = "b35f972822f6=0,26dc4aea9409=1";
		Assert.equals(-1, Active.lookup(table, "ffffffffffff"));
		Assert.equals(-1, Active.lookup(table, "b35f972822f"));
		Assert.equals(-1, Active.lookup(table, "b35f972822f66"));
		Assert.equals(-1, Active.lookup(table, ""));
		Assert.equals(-1, Active.lookup("", "b35f972822f6"));
		// Ids are not numbers: the old numbering names nothing.
		Assert.equals(-1, Active.lookup(table, "1"));
	}
}
