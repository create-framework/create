#!/bin/sh
# Builds one of Create's two compiled halves into the directory given, build/
# by default, and prints its path:
#
#   sh scripts/build.sh package [DIR]   -> DIR/create.mojoc, the precompiled package
#   sh scripts/build.sh library [DIR]   -> DIR/libcreate.so (.dylib on macOS)
#   sh scripts/build.sh both [DIR]      -> both of the above, built at once
#   sh scripts/build.sh key             -> the source's key, which CI caches by
#
# A warning fails either build (--Werror), so none in src/ goes unnoticed:
# the package's covers every function under src/create, and the library's
# covers src/native/libcreate.mojo, which nothing else compiles. The
# compiler's output goes to stderr, whether the result was built or fetched
# from the cache.
#
# A program built against the precompiled package calls into the compiled
# library (src/native/libcreate.mojo) for the run loops, the window, both
# replays, text layout and the captures, so the two must be built from the
# same source; see src/create/_native.mojo. CREATE_LIBRARY_BUILD tells the
# source it is being built as the library, so its call sites call the
# machinery directly. CREATE_NATIVE_FLAGS, when set, is passed on to the
# library's `mojo build`: the tests set it to -D ASSERT=all, so the library's
# debug_asserts run under test too.
#
# Every result is kept in a cache, under a key that hashes everything the
# result is built from: the checkout's path (the package records its source
# paths), the compiler's version, this script, every .mojo file under src/,
# and the kind and flags of the build. A later build with the same key copies
# the result instead of compiling it, so a test run, a switch back to a branch
# or an edit undone costs a copy rather than a build. Since the key covers the
# whole source, a result can only be served for the source it was built from.
#
# The cache is CREATE_BUILD_CACHE, ~/.cache/create by default; set it empty to
# build without one. It keeps the 20 entries used last, about 200 MB.
#
# The result is a fresh copy, so it is newer than the source, as a program
# requires of the library. It replaces the file before it by a rename, so a
# program still running from that file keeps it.
set -eu

# The compiler spends most of a build on one core, so the two halves build
# side by side in about the time of the slower one. Each keeps its output
# until it is done, so their messages don't interleave.
if [ "${1:-}" = both ]; then
    sh "$0" package "${2:-build}" & package=$!
    sh "$0" library "${2:-build}" & library=$!
    status=0
    wait "$package" || status=1
    wait "$library" || status=1
    exit "$status"
fi

root=$(cd "$(dirname "$0")/.." && pwd)
case "$(uname)" in
    Darwin) library_name=libcreate.dylib ;;
    *) library_name=libcreate.so ;;
esac

if command -v sha256sum > /dev/null; then
    sha256=sha256sum
else
    sha256="shasum -a 256"
fi
hash() { $sha256 | cut -d ' ' -f 1; }
# Taken apart from the pipe below, so that a missing compiler or a file that
# can't be read stops the script rather than changing the key: each source
# file's path and the hash of its contents.
version=$(mojo --version)
sources=$(find "$root/src/create" "$root/src/native" -name '*.mojo' \
    | LC_ALL=C sort | xargs $sha256)
source_key=$(printf '%s\n%s\n%s\n' "$root" "$version" "$sources" \
    | cat - "$0" | hash)

kind=${1:-}
case "$kind" in
    key)
        echo "$source_key"
        exit 0
        ;;
    package)
        name=create.mojoc
        flags=
        ;;
    library)
        name=$library_name
        flags=${CREATE_NATIVE_FLAGS:-}
        ;;
    *)
        echo "usage: sh scripts/build.sh package|library|both [DIR], or key" >&2
        exit 2
        ;;
esac
key=$(printf '%s\n%s\n%s\n' "$kind" "$flags" "$source_key" | hash)

build() {
    case "$kind" in
        package) mojo precompile --Werror "$root/src/create" -o "$1" ;;
        # Debug line tables, so a crash inside the library shows the file
        # and line: its machine code is the same as without them (full debug
        # info changes it, so it isn't used), for about 6 MB more.
        # shellcheck disable=SC2086 # $flags is a list of words
        library) mojo build --Werror --emit shared-lib -D CREATE_LIBRARY_BUILD $flags \
            --debug-level=line-tables -I "$root/src" \
            "$root/src/native/libcreate.mojo" -o "$1" ;;
    esac
}

out=${2:-build}
mkdir -p "$out"
# Built or fetched apart, then moved into place, so a failed build leaves the
# file before it alone. On macOS a build also writes a debug bundle beside
# the library, which travels with it.
work=$(mktemp -d "$out/.build.XXXXXX")
trap 'rm -rf "$work"' EXIT

cache=${CREATE_BUILD_CACHE-${XDG_CACHE_HOME:-$HOME/.cache}/create}
entry=${cache:+$cache/$key}

if [ -n "$entry" ] && [ -f "$entry/$name" ] && cp -R "$entry/." "$work/" 2> /dev/null
then
    touch "$entry"  # used last, so pruned last
else
    # A copy cut short by a prune running beside it leaves a partial result.
    find "$work" -mindepth 1 -delete
    if ! build "$work/$name" > "$work/build.log" 2>&1; then
        cat "$work/build.log" >&2
        exit 1
    fi
    # A cache that can't be written to costs the next build its copy, not
    # this build its result.
    if [ -n "$entry" ] && mkdir -p "$cache" \
        && staging=$(mktemp -d "$cache/.staging.XXXXXX")
    then
        # An entry appears whole, by a rename, so a build beside this one
        # never copies half of it. One that finished first keeps its entry.
        if cp -R "$work/." "$staging/"; then
            [ -f "$entry/$name" ] || rm -rf "$entry"
            [ -e "$entry" ] || mv "$staging" "$entry" || true
        fi
        rm -rf "$staging"
        # The 20 entries used last stay; so do staging folders, unless a build
        # was killed while filling one an hour ago.
        ls -1t "$cache" | tail -n +21 | while read -r old; do
            rm -rf "${cache:?}/$old"
        done
        find "$cache" -maxdepth 1 -name '.staging.*' -mmin +60 \
            -exec rm -rf {} +
    fi
fi

cat "$work/build.log" >&2
rm "$work/build.log"
for file in "$work"/*; do
    target="$out/${file##*/}"
    [ -d "$target" ] && rm -rf "$target"
    mv "$file" "$target"
done
echo "$out/$name"
