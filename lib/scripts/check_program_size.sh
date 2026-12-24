#!/bin/sh
# Checks that a program compiles none of Create's machinery: the loops, the
# window, the replays, and the rest of what the compiled library holds (see
# "The compiled library" in lib/ARCHITECTURE.md).
#
#   pixi run check-program-size
#
# It builds each program below to LLVM IR against the package and counts the
# functions it defines. A call that reaches the machinery from the program's
# side instead of through an entry point pulls in hundreds more (the run
# loop alone is about 800), so each program has a limit a little above what
# it defines. Raise a limit with a change that adds to what programs compile
# on purpose, and say why in the commit.
#
# The count catches a call reaching the machinery. It doesn't follow build
# time in general: a few functions can cost the compiler seconds.
set -u

# Each line is a program and its limit:
# - lib/examples/hello, the smallest program
# - lib/scripts/program_size/ui.mojo, a UI added to, updated, drawn, and read
# - lib/scripts/program_size/loaders.mojo, every loader and save called
programs="
lib/examples/hello/main.mojo 160
lib/scripts/program_size/ui.mojo 230
lib/scripts/program_size/loaders.mojo 350
"

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

if ! sh lib/scripts/build.sh package "$out" > /dev/null 2> "$out/package.log"; then
    cat "$out/package.log"
    echo "The library does not compile; the programs' sizes were not checked."
    exit 1
fi

status=0
for program in $(echo "$programs" | cut -d' ' -f1); do
    limit=$(echo "$programs" | grep "^$program " | cut -d' ' -f2)
    if ! mojo build -I "$out" --emit llvm "$program" \
        -o "$out/program.ll" > "$out/program.log" 2>&1; then
        cat "$out/program.log"
        exit 1
    fi
    count=$(grep -c '^define' "$out/program.ll")
    if [ "$count" -gt "$limit" ]; then
        echo "FAIL $program defines $count functions, more than $limit."
        echo "A call from the program's side reaches the library's machinery"
        echo "directly: call it through an entry point (see \"The compiled"
        echo "library\" in lib/ARCHITECTURE.md)."
        status=1
    else
        echo "PASS $program defines $count functions (at most $limit)."
    fi
done
exit $status
