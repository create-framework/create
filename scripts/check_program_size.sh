#!/bin/sh
# Checks that a program compiles none of Create's machinery: the loops, the
# window, the replays and the rest of what the compiled library holds (see
# "The compiled library" in ARCHITECTURE.md).
#
#   pixi run check-program-size
#
# It builds examples/hello to LLVM IR against the package and counts the
# functions it defines. hello defines about 140; a call that reaches the
# machinery from the program's side instead of through an entry point pulls
# in hundreds more (the run loop alone is about 800). The limit leaves room
# for the library to grow a little; raise it with a change that adds to
# what every program compiles on purpose, and say why in the commit.
set -u

limit=160

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

if ! sh scripts/build.sh package "$out" > /dev/null 2> "$out/package.log"; then
    cat "$out/package.log"
    echo "The library does not compile; the program's size was not checked."
    exit 1
fi
if ! mojo build -I "$out" --emit llvm examples/hello/main.mojo \
    -o "$out/hello.ll" > "$out/hello.log" 2>&1; then
    cat "$out/hello.log"
    exit 1
fi

count=$(grep -c '^define' "$out/hello.ll")
if [ "$count" -gt "$limit" ]; then
    echo "FAIL examples/hello defines $count functions, more than $limit."
    echo "A call from the program's side reaches the library's machinery"
    echo "directly: call it through an entry point (see \"The compiled"
    echo "library\" in ARCHITECTURE.md)."
    exit 1
fi
echo "PASS examples/hello defines $count functions (at most $limit)."
