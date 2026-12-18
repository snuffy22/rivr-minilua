#!/bin/sh
# Copyright (C) 2026 René Rebe <rene@exactco.de>
# SPDX-License-Identifier: GPL-2.0-only

set -eu
ulimit -d "${RIVR_MEMLIMIT:-2097152}"
limit=${RIVR_TIMEOUT:-300}
dir=$1/minilua-reference
shift
script=tests/minilua/bench.lua
ms=${BENCH_MS:-5000}
case "$ms" in
    *[!0-9]*|0*) echo "invalid BENCH_MS: $ms" >&2; exit 2 ;;
esac
if [ "$1" = --target ]; then
    shift
    exec timeout "$limit" "$@" --time "$script" "$ms"
fi
runner=$1
half=$(LC_ALL=C awk -v ms="$ms" 'BEGIN { printf "%.1f", ms / 2 }')
rev=b82d612fe6d4d9901e63cb9fb9d7ddd201b03180
digest=339c4f324da933ed2fe7439896af7ec6ccb8f159686f972cdb53a240cfd17fc3
mkdir -p "$dir"
work=$(mktemp -d "$dir/run.XXXXXX")
trap 'rm -rf "$work"' EXIT
source=${MINILUA_C:-$dir/minilua.c}
if [ ! -f "$source" ] && [ -z "${MINILUA_C:-}" ]; then
    curl -fsSL --max-time 60 -o "$work/download" \
        "https://raw.githubusercontent.com/LuaJIT/LuaJIT/$rev/src/host/minilua.c"
    printf '%s  %s\n' "$digest" "$work/download" | sha256sum -c - >/dev/null
    mv "$work/download" "$source"
fi
cp "$source" "$work/minilua.c"
printf '%s  %s\n' "$digest" "$work/minilua.c" | sha256sum -c - >/dev/null
timeout "$limit" ${CC:-cc} -O2 -ffp-contract=off -I"$work" tests/minilua/reference.c \
    -lm -o "$work/reference"

timeout "$limit" "$work/reference" --dump-bytecode "$script" > "$work/c.dump"
timeout "$limit" "$runner" --dump-bytecode "$script" > "$work/rivr.dump"
diff -u "$work/c.dump" "$work/rivr.dump"
printf 'MiniLua bytecode and constants match\n'
timeout "$limit" ${PIN:+taskset -c "$PIN"} "$work/reference" --time "$script" "$half"
printf 'rivr ' >&2
timeout "$limit" ${PIN:+taskset -c "$PIN"} "$runner" --time "$script" "$half"
