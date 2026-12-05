package build;

import hxmutate.runner.CompilerErrors;
import utest.Assert;

class TestCompilerErrors extends utest.Test {
	function testFindsErrorsInMutants() {
		var out = "src/Other.hx:3: characters 1-5 : Unknown identifier : x\r\n"
			+ "hxmutate-mutant[src/Dist.hx|60|65|EqualityOperator|0]:1: character 1 : Cannot compare Meters and Meters\n"
			+ "hxmutate-mutant[src/Dist.hx|60|65|EqualityOperator|0]:1: character 1 : Void should be Bool\n";
		var found = CompilerErrors.inMutants(out);
		Assert.same(["src/Dist.hx|60|65|EqualityOperator|0"], [for (k in found.keys()) k]);
		Assert.equals("Cannot compare Meters and Meters", found.get("src/Dist.hx|60|65|EqualityOperator|0"));
	}
}
