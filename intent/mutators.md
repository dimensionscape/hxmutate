# More mutators

These mutators can make mutants that don't type-check. hxmutate reports those as `CompileError` and runs the rest (see Type safety in `hxmutate.md`). This file adds to the Mutators section of `hxmutate.md`, whose rules hold here too: no mutant is the same as the code it replaces, and code that must stay a constant (a `case` pattern, a default argument, an `inline` variable, a metadata argument) is left alone.

## ArithmeticOperator

| Original | Mutant |
| --- | --- |
| `a + b` | `a - b` |
| `a - b` | `a + b` |
| `a * b` | `a / b` |
| `a / b` | `a * b` |
| `a % b` | `a * b` |

Example: `return width * height;` gives one mutant, `return width / height;`.

A `+` with a string literal on either side joins strings, and is left alone.

Example: `"id-" + n` gives no mutant. `label + n`, where `label` is a `String` variable, gives `label - n`, which is a `CompileError`.

ArithmeticOperator is off unless asked for (see Choosing mutators). Before types are known, a `+` that joins two strings looks like one that adds numbers, and on real code its mutants on strings don't compile: on crossbyte they were most of its mutants that failed.

## UnaryOperator

`-a` becomes `a`, and `~a` becomes `a`. A negative number written as a literal (`-1`) is left alone.

Example: `return -offset;` gives one mutant, `return offset;`.

## UpdateOperator

| Original | Mutant |
| --- | --- |
| `a++` | `a--` |
| `a--` | `a++` |
| `++a` | `--a` |
| `--a` | `++a` |

Example: `count++;` gives one mutant, `count--;`.

## AssignmentOperator

| Original | Mutant |
| --- | --- |
| `a += b` | `a -= b` |
| `a -= b` | `a += b` |
| `a *= b` | `a /= b` |
| `a /= b` | `a *= b` |
| `a %= b` | `a *= b` |
| `a <<= b` | `a >>= b` |
| `a >>= b` | `a <<= b` |
| `a &= b` | `a \|= b` |
| `a \|= b` | `a &= b` |

Example: `total += price;` gives one mutant, `total -= price;`.

A `+=` whose right side is a string literal is left alone, and so is a `*=` or `/=` whose right side is the literal `1` or `-1` (see `precision.md`).

## BlockStatement

The statements of a block are taken out, leaving `{}`. That goes for:

- the body of a function whose return type is written as `Void`;
- the block of an `if`, an `else`, a `for`, a `while`, a `do … while`, a `try` and a `catch`.

Example: `if (dirty) { redraw(); dirty = false; }` gives one BlockStatement mutant, `if (dirty) {}`.

These blocks are left alone:

- an empty block;
- the body of a constructor: it has fields to set and `super` to call;
- the body of a function with any other return type, or none written;
- a block that assigns a variable declared outside it without a value: what follows would use the variable without it being assigned;
- a block that holds a `return`, in an `inline` function: Haxe can't inline a function whose `return` isn't its last step, and the error would fall on every caller;
- a block that ends in a `return` with a value or a `throw`, when that is how its function ends (see `precision.md`).

Example: `var size:Int; if (big) { size = 64; } else { size = 16; }` gives no BlockStatement mutant.

Example: `inline function sign(n:Int):Int { if (n < 0) { return -1; } return 1; }` gives no BlockStatement mutant.

## StringLiteral

A string that isn't empty becomes `""`, and `""` becomes `"hxmutate"`. A string with interpolation (`'id-$n'`) becomes `""` too.

Example: `return "ready";` gives one mutant, `return "";`.

StringLiteral is off unless asked for (see Choosing mutators; the owner, thread dacdab4459a0). In Lime it would mutate the name in each of the `CFFI.load("lime", "lime_…", …)` calls that bind native functions, hundreds of mutants that every test kills at start-up.

## Choosing mutators

`mutator.excludedMutations` in `hxmutate.json` lists mutators to leave out of a run, by name. A name that isn't a mutator is an error (see Exit status in `hxmutate.md`), and the message names it and lists the mutators.

Example: `{"hxml": "test.hxml", "mutator": {"excludedMutations": ["StringLiteral", "BlockStatement"]}}` runs every mutator but those two.

ArithmeticOperator and StringLiteral are off unless asked for. `mutator.includedMutations` lists the ones to add to a run, by name. A name that isn't a mutator is an error, as for `excludedMutations`, and so is a name in both lists.

Example: `{"hxml": "test.hxml", "mutator": {"includedMutations": ["ArithmeticOperator"]}}` runs the mutators that are on, and ArithmeticOperator.
