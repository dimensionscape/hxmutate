package app;

import utest.Assert;

class FirstTest extends utest.Test {
	function testTwo() {
		Assert.isTrue(Two.isTwo(2));
	}
}
