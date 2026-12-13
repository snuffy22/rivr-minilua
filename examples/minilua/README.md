<!-- Copyright (C) 2026 René Rebe <rene@exactco.de> -->
<!-- SPDX-License-Identifier: GPL-2.0-only -->

# MiniLua

MiniLua compiles Lua 5.1 source to in-memory stack bytecode and executes it
in a standalone native rivr binary. It uses rivr's standard library and
Linux system calls. The compiler and VM follow the Lua 5.1.5 behavior
used by LuaJIT's host tool. See the [pinned MiniLua reference](https://github.com/LuaJIT/LuaJIT/blob/b82d612fe6d4d9901e63cb9fb9d7ddd201b03180/src/host/minilua.c)
and the [original Lua license](LICENSE-LUA).

```sh
make minilua
build/minilua script.lua first second
make test-minilua
make bench-minilua
make test-minilua MINILUA_TARGET=ppc MINILUA_RUN=qemu-ppc
```

The script path is in `arg[0]`. Subsequent arguments are strings available
through both `arg[1]` onward and the chunk's `...`. Use `--` to pass a file
name that begins with `--time`. The runner exits with status 1 on file,
syntax or execution errors and 2 on missing command-line arguments. Syntax
and execution diagnostics include a source line. Scripts run to completion
or the first error.

## Supported Lua 5.1 subset

- Values are nil, booleans, IEEE binary64 numbers, byte strings, tables
  and functions. Lua truthiness, equality, numeric or byte-string ordering,
  arithmetic, power, floor-based modulo, unary minus and `not`, short-circuit
  `and` and `or`, concatenation and length are supported. Arithmetic accepts
  numeric strings.
- Source supports ASCII identifiers, decimal literals with optional
  fraction and exponent, integer hexadecimal literals, Lua 5.1 quoted
  strings and escapes, long brackets with optional equals signs, line and
  long comments, and an initial shebang line. Decimal conversion keeps
  17 significant digits and uses floating-point scaling, so hard-to-round
  numbers and extreme exponents can differ from the reference's `strtod`.
  String ordering is by unsigned byte in all locales.
- Statements include assignments, lexical locals, local and global function
  definitions, calls, `do` blocks, `if/elseif/else`, `while`, `repeat/until`,
  numeric and generic `for`, `break` and `return`. Functions support anonymous
  definitions, recursion, mutable shared upvalues, variable arguments, multiple
  arguments and returns, and colon definitions and calls. The final call or
  vararg expression in an expression list expands to multiple values unless
  parenthesized. A bare semicolon is accepted as an empty statement.
- Tables use dynamic hash storage and support positional and keyed
  constructors, indexing, field access and nil deletion. Nil and NaN
  are invalid assignment keys. Table length returns a sequence boundary
  and can differ from other Lua implementations on tables with holes.
  Iteration order is unspecified. A key supplied to `next` must still be
  present in the table.
- Globals are `_G`, `_VERSION`, `arg`, `assert`, `error`, `type`,
  `tonumber`, `tostring`, `print`, `next`, `pairs`, `ipairs`, `rawget`,
  `rawset`, `unpack` and `collectgarbage`. `tonumber` accepts its default
  base or explicit base 10. `collectgarbage` accepts `"collect"` (also
  the default) and `"count"`, which reports the managed heap in KiB.
- The runner accepts source files only. Metatables, weak references,
  finalizers, coroutines, protected calls, function environments, dynamic
  loading, Lua standard-library modules and LuaJIT's `bit` module are
  outside this subset. Runtime calls use growable VM frames and have no
  tail-call optimization. Parser nesting is limited to 200 combined
  expression, function and block levels. Allocation failures from the
  rivr library's source strings and growable arrays use its fatal
  out-of-memory path.

The parser records its first error and returns through rivr's normal
scope cleanup. The VM reports execution errors through the dispatch loop.
This replaces the reference's nonlocal jumps. The mark-and-sweep collector
traces the live frames, stack, local slots, varargs and global environment,
including cycles through tables and closure upvalues.

## Checks and benchmark

The shared language checks and the benchmark use assertions that also run
with Lua 5.1 or the C MiniLua. The rivr-only checks exercise cyclic
garbage, live roots, script arguments, output and error exits. Run the
reference comparisons with `MINILUA_REFERENCE=/path/to/minilua make test-minilua`.

`tests/minilua/bench.lua` creates 2,000 tables of 128 records, walks them
with `ipairs` and calls a closure with mutable state for every record.
It checks the result against 2,911,616,000. After call `i` in one round
the closure has accumulated `2*i*(i+1) + i*bias`. Summing over `i` and
using the sum 6,000 for the round biases gives the expected checksum.

`--time` reads the monotonic clock immediately before and after VM
dispatch. It reports elapsed nanoseconds and collections on stderr,
including allocation and collection during execution. File loading,
lexing, compilation, VM setup and final teardown are outside the interval.
