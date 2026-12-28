#!/bin/sh
# Builds every example and benchmark entrypoint, the project template
# (lib/template/main.mojo), and the logo's generator (assets/logo), and runs each
# one that calls `run` without a window for a few frames, several at a time.
#
#   pixi run run-examples                  -> every entrypoint
#   pixi run run-examples --shard 2/3      -> every 3rd from the 2nd; CI runs 2
#
# A run passes `--headless --frames 30 --cpu`, which `run` reads from the
# command line (see RunSettings.from_arguments), so it runs 30 frames, the
# first included, on the CPU, with no window and no input, then quits. `--cpu`
# keeps a program that picks the GPU, such as lib/benchmarks/frame, off it: the
# runner may have no graphics driver. A stop or a
# raised error in that time fails it, such as a bad argument or a missing
# asset, which a build alone can't see. An example that needs input to do
# anything still has its startup checked.
#
# An entrypoint that doesn't call `run`, a benchmark that times its own loop
# (lib/benchmarks/raster.mojo, lib/benchmarks/ui.mojo) or the logo's generator,
# which would write its files, is only built, with --emit llvm, which stops
# after type-checking and IR generation.
#
# An example's own tests, a test_*.mojo beside its main.mojo, are run as tests.
#
# Building a program type-checks only the `def` bodies it reaches, so this
# catches API drift in examples and benchmarks that neither precompile nor
# the tests see. A warning in an entrypoint fails it (--Werror): an unused
# result is how a discarded `shape.move_to(...)` (a verb returning a new
# value) shows, and nothing else would catch it.
#
# The library is precompiled once, or copied from the build cache, and every
# entrypoint imports the result, as the tests do, and calls into the compiled
# library built beside it (see lib/scripts/build.sh).
set -u

shard=
while [ $# -gt 0 ]; do
    case "$1" in
        --shard)
            case "${2:-}" in
                [1-9]*/[1-9]*) shard=$2 ;;
                *) echo "--shard needs i/n, e.g. 2/3" >&2; exit 1 ;;
            esac
            shift 2
            ;;
        *) echo "usage: pixi run run-examples [--shard i/n]" >&2; exit 1 ;;
    esac
done

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

entrypoints=$(grep -rlE '^def main' lib/examples lib/benchmarks lib/template \
    assets/logo --include='*.mojo' \
    | sort)
if [ -z "$entrypoints" ]; then
    echo "No example or benchmark entrypoints found." >&2
    exit 1
fi
# A shard takes every n-th entrypoint of the sorted list, starting at the
# i-th, as the test shards do.
if [ -n "$shard" ]; then
    index=${shard%/*}
    count=${shard#*/}
    if [ "$index" -gt "$count" ]; then
        echo "--shard $shard: the index is past the count" >&2
        exit 1
    fi
    entrypoints=$(echo "$entrypoints" | awk -v i="$index" -v n="$count" \
        '(NR - 1) % n == i - 1')
fi

# The two halves build at once, since the compiler keeps mostly to one core.
sh lib/scripts/build.sh package "$out" > /dev/null 2> "$out/precompile.log" &
package=$!
sh lib/scripts/build.sh library "$out" > "$out/library" 2> "$out/native.log" &
library=$!
if ! wait "$package"; then
    wait "$library"
    cat "$out/precompile.log"
    echo "The library does not compile; no examples were built."
    exit 1
fi
if ! wait "$library"; then
    cat "$out/native.log"
    echo "The compiled library does not build; no examples were run."
    exit 1
fi
CREATE_LIBRARY=$(cat "$out/library")
export CREATE_LIBRARY OUT="$out"
# Two drawing threads each, since several examples run at once (see
# lib/tests/README.md), and no sound: a runner has no audio device.
export CREATE_THREADS=2 SDL_AUDIO_DRIVER=dummy
export TARGET="${CREATE_TARGET_CPU:+--target-cpu=$CREATE_TARGET_CPU}"

jobs=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
[ "$jobs" -gt 8 ] && jobs=8
# Each path reaches the worker as $1 rather than through -I: BSD xargs (macOS)
# caps a command assembled by -I at 255 bytes, and this one is longer.
echo "$entrypoints" | xargs -n 1 -P "$jobs" sh -c '
    name=$(echo "$1" | tr / _)
    log="$OUT/$name.log"
    # The tests of an example, which import its main.mojo: run as they are,
    # since they start the program themselves.
    case "${1##*/}" in
        test_*)
            if mojo run $TARGET --Werror -I "$OUT" "$1" > "$log" 2>&1; then
                echo "PASS $1 (tests)"
                exit 0
            fi
            echo "FAIL $1"
            cat "$log"
            exit 1
            ;;
    esac
    if ! grep -q "run\[" "$1"; then
        if mojo build $TARGET --Werror -I "$OUT" --emit llvm "$1" \
            -o "$OUT/$name.ll" > "$log" 2>&1; then
            echo "PASS $1 (built)"
            exit 0
        fi
        echo "FAIL $1"
        cat "$log"
        exit 1
    fi
    if ! mojo build $TARGET --Werror -I "$OUT" "$1" -o "$OUT/$name" \
        > "$log" 2>&1; then
        echo "FAIL $1"
        cat "$log"
        exit 1
    fi
    if "$OUT/$name" --headless --frames 30 --cpu >> "$log" 2>&1; then
        echo "PASS $1"
    else
        echo "FAIL $1 (run)"
        cat "$log"
        exit 1
    fi' sh
