#!/bin/sh
# Builds the smoke test into a binary and runs it outside the pixi
# environment, as a `mojo build` program is run: no CONDA_PREFIX, no pixi
# PATH. It draws text, so it has to find FreeType through `load_library`'s
# fallbacks rather than the environment variable pixi sets. It names the
# compiled library with CREATE_LIBRARY, which nothing else would find.
#
# Then runs it again for how it finds the compiled library: with another conda
# environment active, with a relative path to a stale library, and with a path
# to a library that isn't there.
#
#   pixi run check-standalone
set -eu

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# Against a precompiled package, as the tests and examples are built.
sh lib/scripts/build.sh package "$out" > /dev/null
library=$(sh lib/scripts/build.sh library "$out")
mojo build -I "$out" lib/tests/app/test_smoke.mojo -o "$out/smoke"
# A source checkout has nowhere the program would find the compiled library
# on its own, so it is named; an installed package keeps it in the
# environment's lib directory, on the binary's run path.
env -i HOME="$HOME" PATH=/usr/bin:/bin SDL_VIDEODRIVER=dummy \
    CREATE_LIBRARY="$library" "$out/smoke"

# With an environment active that has no Create in it, the library is found by
# its bare name, here through the search path rather than the run path.
mkdir "$out/environment"
env -i HOME="$HOME" PATH=/usr/bin:/bin SDL_VIDEODRIVER=dummy \
    CONDA_PREFIX="$out/environment" \
    LD_LIBRARY_PATH="$out" DYLD_LIBRARY_PATH="$out" "$out/smoke"

# A stale library is refused when it is named by a relative path too, with a
# folder in it or without.
mkdir "$out/stale"
name=$(basename "$library")
cp "$library" "$out/stale/$name"
touch -t 200001010000 "$out/stale/$name"
refuses() { # FOLDER LIBRARY MESSAGE
    if (cd "$1" && env -i HOME="$HOME" PATH=/usr/bin:/bin \
        SDL_VIDEODRIVER=dummy CREATE_LIBRARY="$2" \
        LD_LIBRARY_PATH="$out" DYLD_LIBRARY_PATH="$out" "$out/smoke") \
        > "$out/log" 2>&1 || ! grep -q "$3" "$out/log"; then
        cat "$out/log"
        echo "CREATE_LIBRARY=$2: expected a failure saying: $3" >&2
        exit 1
    fi
}
refuses "$out" "stale/$name" "is older than"
refuses "$out/stale" "$name" "is older than"

# A library named but missing is an error, though the search path has another.
refuses "$out" "$out/missing/$name" "does not exist"
