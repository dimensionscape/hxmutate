package hxcpp;

import hxmutate.runner.CppErrors;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;

/** Reading the C++ compiler's errors, and finding the Haxe a generated file is made from. **/
class TestCppErrors extends utest.Test {
	static inline var DIR = "fixtures/hxcpp/out/errors";

	function testMsvc() {
		var e = CppErrors.parse("Compiling group: haxe\n./src/_Cell/Cell_Impl_.cpp(39): error C3861: 'hxm_not_written': identifier not found\nError: Build failed", "C:/p/out");
		Assert.equals(1, e.length);
		Assert.equals("src/_Cell/Cell_Impl_.cpp", e[0].file);
		Assert.equals(39, e[0].line);
		Assert.equals("error C3861: 'hxm_not_written': identifier not found", e[0].message);
	}

	function testMsvcWithAColumnAndAnAbsolutePath() {
		var e = CppErrors.parse("C:\\p\\out\\src\\Buffer.cpp(7,12): fatal error C1083: Cannot open include file", "C:/p/out");
		Assert.equals("src/Buffer.cpp", e[0].file);
		Assert.equals(7, e[0].line);
		Assert.equals("fatal error C1083: Cannot open include file", e[0].message);
	}

	function testGcc() {
		var e = CppErrors.parse("src/pack/Buffer.cpp: In static member function 'x':\nsrc/pack/Buffer.cpp:30:12: error: 'hxm_not_written' was not declared in this scope\n   30 |   return hxm_not_written(a, b);\ninclude/pack/Buffer.h:9:1: error: expected ';'", "/p/out");
		Assert.equals(2, e.length);
		Assert.equals("src/pack/Buffer.cpp", e[0].file);
		Assert.equals(30, e[0].line);
		Assert.equals("error: 'hxm_not_written' was not declared in this scope", e[0].message);
		Assert.equals("include/pack/Buffer.h", e[1].file);
	}

	/** hxcpp prints a failed compile's output after `Error: `, so clang's first error, the first line it prints, starts with it. **/
	function testClangAfterHxcppsErrorPrefix() {
		var e = CppErrors.parse("Error: src/Buffer.cpp:45:9: error: use of undeclared identifier 'hxm_not_written'\n   45 |   return hxm_not_written(a, b);\n      |          ^\n1 error generated.", "/p/out");
		Assert.equals(1, e.length);
		Assert.equals("src/Buffer.cpp", e[0].file);
		Assert.equals(45, e[0].line);
		Assert.equals("error: use of undeclared identifier 'hxm_not_written'", e[0].message);
	}

	function testMsvcAfterHxcppsErrorPrefix() {
		var e = CppErrors.parse("Error: ./src/Buffer.cpp(39): error C3861: 'hxm_not_written': identifier not found", "C:/p/out");
		Assert.equals(1, e.length);
		Assert.equals("src/Buffer.cpp", e[0].file);
		Assert.equals(39, e[0].line);
	}

	function testAnErrorOutsideTheBuildFolderHasNoFile() {
		var e = CppErrors.parse("C:/HaxeToolkit/haxe/lib/hxcpp/4,3,2/include/hx/Object.h(10): error C2143: syntax error", "C:/p/out");
		Assert.equals(1, e.length);
		Assert.isNull(e[0].file);
	}

	function testWarningsAndHaxeErrorsAreNotCppErrors() {
		Assert.equals(0, CppErrors.parse("src/A.hx:3: characters 3-9 : Type not found : B\nsrc/x.cpp(3): warning C4996: old\nsrc/x.cpp:3:1: warning: unused", "out").length);
	}

	function testLinesAreAsPrinted() {
		Assert.same(["./src/A.cpp(3): error C2065: 'x': undeclared identifier"], CppErrors.lines("Compiling group: haxe\n  ./src/A.cpp(3): error C2065: 'x': undeclared identifier  \n - src/B.cpp"));
	}

	function testTheHaxeTypeOfAnAbstractAndOfAPrivateClass() {
		Assert.equals("Cell", CppErrors.haxeType("_Cell.Cell_Impl_"));
		Assert.equals("pack.Cell", CppErrors.haxeType("pack._Cell.Cell_Impl_"));
		Assert.equals("pack.Buffer", CppErrors.haxeType("pack.Buffer"));
		Assert.equals("_Calc.Helper", CppErrors.haxeType("_Calc.Helper"));
	}

	function testTheHaxeFileAndLineOfAGeneratedFile() {
		write("src/pack/Buffer.cpp", 'HX_LOCAL_STACK_FRAME(_hx_pos_ab12_3_before,"pack.Buffer","before",0x1,"pack.Buffer.before","pack/Buffer.hx",3,0x2)\nvoid f(){\n\tHXLINE(   4)\t\tint a;\n\tHXDLIN(   4)\t\tint b;\n\tHXLINE(   6)\t\tint c;\n\tHXDLIN(   6)\t\treturn bad(a, b);\n\tHXLINE(   1)\t\treturn worse(a, b);\n}\n');
		var s = CppErrors.origin(DIR, "src/pack/Buffer.cpp", 4);
		Assert.equals("pack.Buffer", s.type);
		Assert.equals("pack/Buffer.hx", s.file);
		Assert.equals(4, s.line);
		Assert.equals(6, CppErrors.origin(DIR, "src/pack/Buffer.cpp", 7).line);
		// The made-up line 1 of a mutant's code is passed over.
		Assert.equals(6, CppErrors.origin(DIR, "src/pack/Buffer.cpp", 8).line);
		// A header says nothing of its own: the class's source file does.
		var h = CppErrors.origin(DIR, "include/pack/Buffer.h", 9);
		Assert.equals("pack/Buffer.hx", h.file);
		Assert.equals(0, h.line);
	}

	function testADebugBuildNamesItsSourceToo() {
		write("src/Calc.cpp", 'void f(){\n\tHX_STACK_FRAME("Calc","isAdult","Calc.isAdult","Calc.hx",3,0x1)\n\tHXLINE(3)\n}\n');
		Assert.equals("Calc.hx", CppErrors.origin(DIR, "src/Calc.cpp", 3).file);
		Assert.equals("Calc", CppErrors.origin(DIR, "src/Calc.cpp", 3).type);
	}

	function testGeneratedCodeWithNoHaxeFileIsUnknown() {
		write("src/__boot__.cpp", "void boot() {}\n");
		Assert.isNull(CppErrors.origin(DIR, "src/__boot__.cpp", 1));
		Assert.isNull(CppErrors.origin(DIR, "src/Missing.cpp", 1));
	}

	function write(file:String, text:String) {
		var path = DIR + "/" + file;
		var at = path.lastIndexOf("/");
		mkdirs(path.substr(0, at));
		File.saveContent(path, text);
	}

	static function mkdirs(path:String) {
		if (FileSystem.exists(path))
			return;
		var at = path.lastIndexOf("/");
		if (at > 0)
			mkdirs(path.substr(0, at));
		FileSystem.createDirectory(path);
	}
}
