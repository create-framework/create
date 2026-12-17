#!/bin/sh
# Runs lib/tests/**/test_*.mojo files, several at a time.
#
#   pixi run test                  -> every test file
#   pixi run test drawing          -> lib/tests/drawing/
#   pixi run test drawing audio    -> both
#   pixi run test canvas           -> lib/tests/**/test_canvas.mojo
#   pixi run test lib/tests/math/test_tween.mojo
#   pixi run test --jobs 4 drawing -> pin the worker count (default nproc, max 8)
#   pixi run test -j 4 drawing     -> the same
#   pixi run test --shard 2/4      -> the second quarter of the files
#
# A target is resolved as a path that exists as given, then as a subpackage
# directory under lib/tests/, then as a test file name without its test_ prefix.
#
# Each file is its own program, so the only shared state between them is the
# filesystem — and every scratch path is already namespaced per file, so the
# files are independent and the order they run in does not matter.
#
# Output is buffered per file and only printed in full when that file fails:
# interleaved PASS lines from a dozen concurrent runs are unreadable, and a
# failure is the only time the detail is wanted. The exception is a SKIP line
# from a passing file (a GL test with no context): it is printed under the
# PASS, since a skipped test passing silently looks like a tested one.
set -u

jobs=
shard=
while :; do
    case "${1:-}" in
        -j|--jobs)
            [ -n "${2:-}" ] || { echo "$1 needs a worker count" >&2; exit 1; }
            jobs=$2
            shift 2
            ;;
        --shard)
            case "${2:-}" in
                *[!0-9/]* | */*/* | 0* | */0*) ;;
                [1-9]*/[1-9]*) shard=$2 ;;
            esac
            [ -n "$shard" ] || { echo "$1 needs i/n, e.g. 2/4" >&2; exit 1; }
            shift 2
            ;;
        *) break ;;
    esac
done
if [ -z "$jobs" ]; then
    jobs=$(nproc 2>/dev/null || echo 4)
    [ "$jobs" -gt 8 ] && jobs=8
fi

export SDL_AUDIO_DRIVER=dummy
# Two threads for a CPU replay: up to 8 test files run at once, and each
# would otherwise start a thread for every core. Only a large or busy frame
# draws in tiles; render/test_tiled_replay.mojo and render/test_pool.mojo
# test the tiled replay directly.
export CREATE_THREADS=2
# Every debug_assert on, in the test files, the package, and the compiled
# library alike: they check Create's own invariants, which only the tests
# exercise this thoroughly.
export ASSERTS="-D ASSERT=all"
export CREATE_NATIVE_FLAGS="$ASSERTS"
# The CPU the tests and the compiled library are built for, when
# CREATE_TARGET_CPU names one, rather than the CPU they are built on. Mojo's
# compile cache keys a result by the CPU it was built for, and CI's runners
# have several different CPUs, so CI sets it to x86-64-v3: a result one
# runner caches then serves them all. lib/tests/_stops.mojo and lib/scripts/build.sh
# read it too.
export TARGET="${CREATE_TARGET_CPU:+--target-cpu=$CREATE_TARGET_CPU}"
# A test file is compiled with --Werror, as the library is (lib/scripts/build.sh),
# and so is a stop-cases file, which lib/tests/_stops.mojo builds: a warning in a
# test is as likely a mistake as one in the library.

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
export LOGS="$logs"

[ $# -eq 0 ] && set -- lib/tests
files=
for target in "$@"; do
    if [ -e "$target" ]; then
        found=$(find "$target" -name 'test_*.mojo')
    elif [ -d "lib/tests/$target" ]; then
        found=$(find "lib/tests/$target" -name 'test_*.mojo')
    else
        found=$(find lib/tests -name "test_$target.mojo")
    fi
    if [ -z "$found" ]; then
        echo "no tests for: $target" >&2
        echo "subpackages: $(ls -d lib/tests/*/ | sed 's|lib/tests/||; s|/$||' \
            | grep -vx 'fixtures\|assets' | tr '\n' ' ')" >&2
        exit 1
    fi
    files="$files
$found"
done
files=$(echo "$files" | sed '/^$/d' | sort -u)

# A shard takes every n-th file of the sorted list, starting at the i-th, so
# each gets its share of the costly render tests rather than a run of them.
# CI runs the shards on separate runners: a cold build of the whole suite is
# more CPU than one runner gets through quickly.
if [ -n "$shard" ]; then
    index=${shard%/*}
    count=${shard#*/}
    if [ "$index" -gt "$count" ]; then
        echo "--shard $shard: the index is past the count" >&2
        exit 1
    fi
    files=$(echo "$files" | awk -v i="$index" -v n="$count" \
        '(NR - 1) % n == i - 1')
    [ -n "$files" ] || { echo "--shard $shard: no files" >&2; exit 1; }
fi

# The library is compiled once, here, and every test file imports the
# result; the machinery the package calls into is built once too, beside it.
# Against src each file would parse and elaborate the whole package again,
# most of a render test's build time. Both come from the build cache when the
# source is one they were built from before, and are built otherwise, so
# neither is ever stale (see lib/scripts/build.sh). The two build at once, since
# the compiler keeps mostly to one core.
sh lib/scripts/build.sh package "$logs" > /dev/null 2> "$logs/precompile" &
package=$!
# The compiled library the tests call into, built from the same source as the
# package, so neither can be stale against the other.
sh lib/scripts/build.sh library "$logs" > "$logs/library" 2> "$logs/native" &
library=$!
if ! wait "$package"; then
    wait "$library"
    cat "$logs/precompile"
    echo "The library does not compile; no tests were run."
    exit 1
fi
if ! wait "$library"; then
    cat "$logs/native"
    echo "The compiled library does not build; no tests were run."
    exit 1
fi
CREATE_LIBRARY=$(cat "$logs/library")
export CREATE_LIBRARY

# Each path reaches the worker as $1 rather than through -I: BSD xargs (macOS)
# caps a command assembled by -I at 255 bytes, and this one is longer.
if ! echo "$files" | xargs -n 1 -P "$jobs" sh -c '
    log="$LOGS/$(echo "$1" | tr / _).log"
    if mojo run $ASSERTS $TARGET --Werror -I "$LOGS" -I lib/tests "$1" > "$log" 2>&1; then
        skips=$(grep "SKIP" "$log" | sed "s/^/    /")
        # One write, so a concurrent worker cannot land between the lines.
        printf "PASS %s%s\n" "$1" "${skips:+
$skips}"
    else
        echo "FAIL $1"
        touch "$log.failed"
    fi' sh
then
    # A worker never fails (a failing test is a .failed file), so this is
    # xargs itself: nothing reliable ran.
    echo "The test runner failed; the results above are incomplete."
    exit 1
fi

failed=$(ls "$logs" | grep '\.failed$' || true)
[ -z "$failed" ] && { echo "All test files passed."; exit 0; }

for f in $failed; do
    echo
    echo "=== ${f%.log.failed} ==="
    cat "$logs/${f%.failed}"
done
exit 1
