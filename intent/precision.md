# Precision

Refinements to what `hxmutate.md` and `mutators.md` mutate, to how hxmutate handles a mutant that doesn't compile, and to how a mutant's text is shown. Each removes a case where hxmutate is safe but coarse, or gives mutants that waste time. This file adds to `hxmutate.md` and `mutators.md`, and replaces the two rules it names.

## Only code the source holds

A mutant's location is the code it replaces: the text of the source file from the mutant's start to its end is the original expression. Where that isn't so, a macro wrote the code and gave it a position of the user's, and there is no mutant.

This adds to Only code in its own place in `hxmutate.md`, which looks at where a position is and not at what is there.

Example: a build macro wraps every method body: `macro @:pos(body.pos) { if (Log.enabled == true) Log.enter(); $body; }`. The `==` it wrote has the position of the method's body, in the method's own file and inside the method. The source text at that position is the body, not `Log.enabled == true`: no mutant for it. The mutants inside the body itself are unchanged.

## Finding the file

When the compiler's error names no file with mutants, and the build compiles with no mutant in it, hxmutate finds the file whose mutants break the build. That file's mutants are `CompileError`, with the compiler's message as their `statusReason`, and every other mutant runs.

This replaces the rule in Type safety in `hxmutate.md` that such an error stops the run.

Example: a macro reads `src/Config.hx` when another class is built, and fails on a mutated expression there with an error at a position in the macro's own file and no call trace. The mutants of `src/Config.hx` are `CompileError`; the run goes on.

## Narrowing a compile error

When an error away from any mutant made hxmutate leave out every mutant of a function or a file (see Type safety in `hxmutate.md`), it then finds which of those mutants cause the error. Only they are `CompileError`; the others are put back and run.

Example: the function `len` in a class under `@:nullSafety`:

```haxe
public static function len(s:Null<String>, max:Int):Int {
	if (s != null)
		return s.length > max ? max : s.length;
	return 0;
}
```

The three mutants of `s != null` stop `s.length` from compiling and are `CompileError`. The four mutants of `s.length > max` (two from EqualityOperator, `true` and `false`) compile without them, and run.

## No `{}` that leaves a function without its return

BlockStatement leaves alone a block that ends in `return` with a value, or in `throw`, when that block is how its function ends: the function's last statement, or a branch of an `if`, `else` or `switch` that is. Emptying it would leave the function without a return, and the mutant would always be `CompileError`.

This adds to the blocks that are left alone in BlockStatement in `mutators.md`.

Example: `function sign(c:Bool):Int { if (c) { return 1; } else { return -1; } }` gives no BlockStatement mutant. Both used to be `CompileError` with `Missing return: Int`.

## No swap that changes nothing

AssignmentOperator doesn't swap `*=` and `/=` when the right side is the literal `1` or `-1`. Both forms give the same value, so no test could ever kill the mutant.

Example: `x *= -1;` gives no mutant.

## The code that was compiled

A mutant's text, in the report, in `survivors.txt` and in the progress lines, is the code of the branch that was compiled. Lines with `#if`, `#elseif`, `#else` and `#end` are left out.

Example: the source has `#if flash Std.isOfType #else Std.is #end (object, ByteArrayData)`. On a Neko build the mutant's text is `Std.is(object, ByteArrayData)`.
