#!/bin/sh
# Copyright (C) 2026 René Rebe <rene@exactco.de>
# SPDX-License-Identifier: GPL-2.0-only

set -eu
limit=${RIVR_TIMEOUT:-300}
ulimit -d "${RIVR_MEMLIMIT:-2097152}"
out=${MINILUA_TEST_OUT:-tmp/minilua}
mkdir -p "$out"

timeout "$limit" "$@" tests/minilua/semantics.lua first second
printf 'ok\t42\ttrue\n' > "$out/gc.expect"
timeout "$limit" "$@" tests/minilua/gc.lua first second > "$out/gc.out"
cmp "$out/gc.expect" "$out/gc.out"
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
