<!-- Copyright (C) 2026 René Rebe <rene@exactco.de> -->
<!-- SPDX-License-Identifier: GPL-2.0-only -->

# MiniLua

MiniLua compiles Lua 5.1 source to 32-bit register bytecode and executes it
in a standalone native rivr binary. It uses rivr's standard library and
Linux system calls. The VM follows the Lua 5.1.5 implementation in LuaJIT's
host tool for the subset below. See the [pinned MiniLua reference](https://github.com/LuaJIT/LuaJIT/blob/b82d612fe6d4d9901e63cb9fb9d7ddd201b03180/src/host/minilua.c)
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
name that starts with `--`. The runner exits with status 1 on file,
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
- Tables use an array for dense positive integer keys and chained hash
  nodes for other keys. They support positional and keyed
  constructors, indexing, field access and nil deletion. Nil and NaN
  are invalid assignment keys. Table length returns a sequence boundary
  and can differ from other Lua implementations on tables with holes.
  Iteration order is unspecified. Traversal with `next` supports deleting
  the current entry.
- Globals are `_G`, `_VERSION`, `arg`, `assert`, `error`, `type`,
  `tonumber`, `tostring`, `print`, `next`, `pairs`, `ipairs`, `rawget`,
  `rawset`, `unpack` and `collectgarbage`. `tonumber` accepts its default
  base or explicit base 10. `collectgarbage` accepts `"collect"` (also
  the default) and `"count"`, which reports the managed heap in KiB.
- The runner accepts source files only. Metatables, weak references,
  finalizers, coroutines, protected calls, function environments, dynamic
  loading, Lua standard-library modules and LuaJIT's `bit` module are
  outside this subset. Calls share a growable register stack. Tail calls
  to Lua functions reuse the caller's frame. Functions use at most 249
  registers and 60 upvalues. Parser nesting is limited to 200 combined
  expression, function and block levels. Allocation failures from the
  rivr library's source strings and growable arrays use its fatal
  out-of-memory path.

The parser records its first error and returns through rivr's normal
scope cleanup. The VM reports execution errors through the dispatch loop.
This replaces the reference's nonlocal jumps. Captured variables refer to
open stack slots until the scope closes. The incremental collector uses
alternating white colors, write barriers and separate string and object
sweeps. Its work budget and pause follow Lua 5.1's defaults.

## Checks and benchmark

The shared language checks and the benchmark use assertions that also run
with Lua 5.1 or the C MiniLua. The rivr-only checks exercise cyclic
garbage, live roots, script arguments, output and error exits. Run the
reference comparisons with `MINILUA_REFERENCE=/path/to/minilua make test-minilua`.

`make bench-minilua` splits a five-second wall-time budget equally between
the C and rivr VMs. Set `BENCH_MS` to a positive integer to change the total
in milliseconds. A cross build runs just the target VM for the full budget.
Compare rounds per second, since each VM completes as much work as it can
in its allotted time.

Each round of `tests/minilua/bench.lua` creates a table of 128 records,
walks it with `ipairs` and calls a closure with mutable state for every
record. After call `i` the closure has accumulated `2*i*(i+1) + i*bias`.
Seven rounds cover all biases from 0 through 6 and must sum to 10,190,656.
After each group the script checks the sum and calls `bench_elapsed(rounds)`
to report progress and read the elapsed milliseconds. This function is
available under `--time`. The VM stops at the first group boundary at or
after its deadline. Running the script without a budget argument checks
just one group.

`make bench-minilua` downloads the pinned C file into the build tree on
first use, checks its SHA-256 and builds the timing wrapper with
`$CC -O2 -ffp-contract=off`. Set `MINILUA_C=/path/to/minilua.c` for an
offline copy. The rivr build uses the same optimization and contraction
settings. Set `PIN` to run both on one logical CPU. Use `MINILUA_TARGET`
for a cross build.

Before timing, the host benchmark compares `--dump-bytecode` output for
every prototype in the workload, including register counts, instructions,
closure bindings and constants. A difference stops the benchmark. Both
runners open the main frame and finish a full collection before reading
`CLOCK_MONOTONIC` immediately around VM dispatch. The interval includes
calls, allocation, incremental collection and the Lua checksum assertion.
Loading, compilation, setup, reporting and teardown are outside it.

The port uses rivr's allocator and a smaller set of built-ins. The C runner
opens its original libraries and uses libc allocation. Live heap sizes
and collection counts can therefore differ even with identical bytecode.

The earlier 2,000-round measurements below used a Ryzen 9 7950X virtual
CPU pinned to logical CPU 2. Both compilers
targeted baseline x86-64 (SSE2) at `-O2 -ffp-contract=off`. Each row
records one execution per VM.

| Register allocator | C (GCC 14.2.0) | rivr | rivr time relative to C |
| --- | ---: | ---: | ---: |
| Initial measurement | 37.034 ms | 38.199 ms | +3.15% |
| Compare call saves with eviction | 38.694 ms | 39.647 ms | +2.46% |
| Rebuild addresses at less frequent uses | 35.295 ms | 34.577 ms | −2.04% |
| Reuse stack slots across calls | 35.470 ms | 34.715 ms | −2.13% |

The [compiler findings](#rivr-compiler-findings) explain the three
changes to generated code. A single run per VM cannot isolate the
timing effect of each change.

For the last three rows, `perf stat` counted user-mode events over the whole
process, including startup and teardown. The dispatch counters
(`ls_dispatch.ld_dispatch` and `ls_dispatch.store_dispatch`) include
ordinary program loads and stores as well as register spills.

| Event | C | rivr (328 B) | C | rivr (344 B) | C | rivr (312 B) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Cycles | 188,526,329 | 189,646,799 | 185,819,612 | 184,107,300 | 185,188,951 | 185,002,145 |
| Instructions | 740,855,976 | 767,717,160 | 740,855,905 | 756,372,963 | 740,855,916 | 756,372,960 |
| Load dispatches | 194,783,072 | 200,023,898 | 193,126,379 | 192,850,878 | 193,886,431 | 192,445,662 |
| Store dispatches | 112,039,455 | 111,323,581 | 111,081,189 | 109,506,502 | 111,645,793 | 109,318,057 |
| Branches | 145,208,985 | 121,797,850 | 145,208,920 | 121,797,687 | 145,208,931 | 121,797,684 |
| Branch misses | 638,788 | 120,364 | 534,481 | 44,914 | 567,508 | 46,787 |

Earlier untimed instrumentation counted 5,156,013 dispatches, 258,000
tables and 16,000 resizes in each VM. C completed 668 collections and
rivr completed 1,002. The timings measure the two runtimes together
with their generated code.

## rivr compiler findings

MiniLua exposed three opportunities in the shared [register allocator](../../codegen/regalloc.cc).
The assembly and frame sizes below are for x86-64 at `-O2`.

1. **Compare saving across calls with eviction and spilling** (`056567cd`).
   Linear scan considered saving a value around a call only after ruling
   out eviction. It now compares all three costs, including the cost of
   displacing other live values. This removed three stack stores and one
   reload from the common bytecode decode block.
   [callpressure.rv](../../tests/opt/callpressure.rv) checks that a rare
   call in a loop does not force the input pointer onto the stack.
2. **Recompute indexed addresses at less frequent uses** (`37f838e8`).
   The destination address occupied a register in the loop header while
   the VM reloaded its prototype pointer on every iteration. The
   [x86 backend](../../codegen/x86/x86.h) now recognizes indexed `LEA` as
   a pure calculation. When both inputs remain available and unchanged,
   the allocator can rebuild the address at its uses and retry allocation
   of the loop invariant. This removed the last stack reload. The VM still
   reads the code pointer from the prototype. [make test-minilua](../../tests/minilua/run.sh)
   checks that the common decode block has no stack accesses.
3. **Reuse stack slots across calls** (`ed1d80c1`).
   Keeping the prototype in a register changed which values needed saving
   across calls. Reserving one 8-byte slot per value raised the count from
   six to eight and the `run` frame from 328 to 344 bytes. No call needed
   more than three saves. The allocator now reserves slots by peak demand
   for each size and alignment. Five fewer slots saved 40 bytes before
   alignment. With 8 bytes of padding the frame is 312 bytes. Only the
   frame size and stack offsets changed in `run`.
   [callslots.rv](../../tests/opt/callslots.rv) checks that two loops share
   slots while simultaneous saves remain distinct.

Cross-target testing also exposed a **PowerPC syscall correctness bug**
(`056567cd`). Vector spills could use `r0` for an offset after the syscall
number had been placed there. [Instruction selection](../../codegen/ppc/isel.cc)
now keeps the number as an operand of the syscall. The
[emitter](../../codegen/ppc/emit.cc) moves it into `r0` immediately before
`sc`, after any spills.
