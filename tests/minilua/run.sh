#!/bin/sh
# Copyright (C) 2026 René Rebe <rene@exactco.de>
# SPDX-License-Identifier: GPL-2.0-only

set -eu
limit=${RIVR_TIMEOUT:-300}
ulimit -d "${RIVR_MEMLIMIT:-2097152}"
out=${MINILUA_TEST_OUT:-tmp/minilua}
mkdir -p "$out"

# Identify the x86-64 instruction decode block by its indexed fetch and
# six-bit opcode mask, independent of block numbers and register choices.
if [ -n "${MINILUA_COMPILER:-}" ]; then
    timeout "$limit" "$MINILUA_COMPILER" --target x86-64 -O2 -ffp-contract=off -S \
        -o "$out/decode" examples/minilua/main.rv > "$out/decode.s"
    awk '
        /^run:/ { vm = 1 }
        vm && (/^\.Lb/ || /^$/) {
            if (fetch && mask) { found = 1; bad += stack }
            fetch = mask = stack = 0
            if (!NF) vm = 0
        }
        vm && /ld32u.*<< 2$/ { fetch = 1 }
        vm && /andi.*, 63$/ { mask = 1 }
        vm && /rsp/ { stack = 1 }
        END { exit !found || bad }
    ' "$out/decode.s" || { echo "Missing or spilled MiniLua decode block" >&2; exit 1; }
fi

timeout "$limit" "$@" tests/minilua/semantics.lua first second
printf 'ok\t42\ttrue\n' > "$out/gc.expect"
timeout "$limit" "$@" tests/minilua/gc.lua first second > "$out/gc.out"
cmp "$out/gc.expect" "$out/gc.out"
# A zero deadline still completes and checks one full bias cycle.
timeout "$limit" "$@" --time tests/minilua/bench.lua 0 2> "$out/bench.log"
grep -q '^7 rounds, .* rounds/s$' "$out/bench.log" || { cat "$out/bench.log" >&2; exit 1; }
if [ -n "${MINILUA_REFERENCE:-}" ]; then
    timeout "$limit" "$MINILUA_REFERENCE" tests/minilua/semantics.lua first second
    timeout "$limit" "$MINILUA_REFERENCE" tests/minilua/bench.lua
    timeout "$limit" "$@" tests/minilua/bench.lua
fi

reject() {
    msg=$1
    shift
    status=0
    timeout "$limit" "$@" "$out/error.lua" > "$out/error.out" 2> "$out/error.err" || status=$?
    if [ "$status" -ne 1 ] || ! grep -F "$msg" "$out/error.err"; then
        cat "$out/error.err" >&2
        return 1
    fi
}

printf 'local value =\n' > "$out/error.lua"
reject ':2: expected expression' "$@"
printf 'local function fail()\n    return nil + 1\nend\nfail()\n' > "$out/error.lua"
reject ':2: attempt to perform arithmetic' "$@"
printf 'local t = {}\nt[0/0] = 1\n' > "$out/error.lua"
reject ':2: table index is nil or NaN' "$@"
printf 'local function f() return ... end\n' > "$out/error.lua"
reject ':1: cannot use ...' "$@"
printf 'break\n' > "$out/error.lua"
reject ':1: break outside a loop' "$@"
awk 'BEGIN { printf "return "; for (i = 0; i < 1000; i++) printf "("; print "1" }' > "$out/error.lua"
reject ':1: syntax nested too deeply' "$@"
printf 'MiniLua checks passed\n'
