#!/usr/bin/env bash
# Resolve a benchmark name to a path and run it.
#
#   pixi run benchmark raster        -> lib/benchmarks/raster.mojo
#   pixi run benchmark frame --cpu   -> extra arguments are passed through
#
# It runs against build/lib/create.mojoc, which the pixi task rebuilds first only
# when the library changed, so the library is not recompiled on every run.
set -e

name="$1"
if [ -z "$name" ]; then
    echo "usage: pixi run benchmark <name> [args...]" >&2
    echo >&2
    ls lib/benchmarks/*.mojo | sed 's|lib/benchmarks/||; s|\.mojo$||' >&2
    exit 1
fi
shift

if [ ! -f "lib/benchmarks/$name.mojo" ]; then
    echo "no such benchmark: $name" >&2
    exit 1
fi

exec mojo run -I build/lib "lib/benchmarks/$name.mojo" "$@"
