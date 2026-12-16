import utest.Assert;

class TableTest extends utest.Test {
	function testSquares() {
		Assert.equals(4, Table.at(2));
		Assert.equals(16, Table.at(3));
	}
}
