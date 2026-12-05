package rt;

import hxmutate.rt.Active;
import utest.Assert;

class TestActive extends utest.Test {
	function testNoMutantIsActiveWithoutTheVariable() {
		// HXMUTATE_ACTIVE is unset or empty here, and this build holds no mutants.
		Assert.isFalse(Active.is(0));
		Assert.isFalse(Active.is(1));
	}
}
