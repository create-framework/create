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
# debug_asserts run under test too. CREATE_TARGET_CPU, when set, is the CPU
# the library is built for, such as x86-64-v3, rather than the one it is
# built on; CI and recipe/recipe.yaml set it.
#
# Every result is kept in a cache, under a key that hashes everything the
# result is built from: the checkout's path (the package records its source
# paths), the compiler's version, the CPU, this script, the .mojo files it is
# compiled from, and the kind and flags of the build. The compiler targets the
# CPU it runs on, so a result built on one machine can stop with an illegal
# instruction on another, such as CI's runners, which differ from run to run.
# With CREATE_TARGET_CPU set, the CPU in the key is that target instead, so a
# result serves every machine that has the target's instructions.
# A later build with the same key copies the result instead of compiling it,
# so a test run, a switch back to a branch or an edit undone costs a copy
# rather than a build. Since the key
# covers all of that source, a result can only be served for the source it
# was built from.
#
# The package is compiled from every file under src/create. The library is
# compiled from src/native and the packages it reaches through their imports,
# found by following every `from create.<package>` from src/native on, so a
# change to a package it doesn't reach, such as files, leaves its key alone.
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
# Each source file's path and the hash of its contents, for the files and
# folders given. Taken apart from the pipes below, so that a missing compiler
# or a file that can't be read stops the script rather than changing the key.
sources() {
    find "$@" -name '*.mojo' | LC_ALL=C sort | xargs $sha256
}
# The key of a build from the files and folders given.
source_key() {
    _sources=$(sources "$@")
    printf '%s\n%s\n%s\n%s\n' "$root" "$version" "$cpu" "$_sources" \
        | cat - "$0" | hash
}
# The packages the files and folders given import, by name.
imports() {
    { grep -rhoE '(from|import) create\.[a-z_]+' "$@" || true; } \
        | sed 's/.*create\.//' | LC_ALL=C sort -u
}
# A package's source: a folder, or a leaf's single file.
package_path() {
    if [ -d "$root/src/create/$1" ]; then
        echo "$root/src/create/$1"
    else
        echo "$root/src/create/$1.mojo"
    fi
}

version=$(mojo --version)
# The CPU the compiler builds for: the target given, or else this machine's
# model and features.
target=${CREATE_TARGET_CPU:+--target-cpu=$CREATE_TARGET_CPU}
if [ -n "$target" ]; then
    cpu="$(uname -m) $target"
else
    case "$(uname)" in
        Darwin) cpu=$(sysctl -n machdep.cpu.brand_string) ;;
        *) cpu=$(grep -E '^(model name|flags|Features|CPU implementer|CPU part)' \
            /proc/cpuinfo | LC_ALL=C sort -u) ;;
    esac
fi
kind=${1:-}
out=${2:-build}
case "$kind" in
    key)
        source_key "$root/src/create" "$root/src/native"
        exit 0
        ;;
    package)
        name=create.mojoc
        flags=
        sources_key=$(source_key "$root/src/create")
        ;;
    library)
        name=$library_name
        flags=${CREATE_NATIVE_FLAGS:-}
        reached=
        queue=$(imports "$root/src/native")
        while [ -n "$queue" ]; do
            next=
            for package in $queue; do
                case " $reached " in *" $package "*) continue ;; esac
                reached="$reached $package"
                next="$next $(imports "$(package_path "$package")")"
            done
            queue=$next
        done
        set -- "$root/src/native" "$root/src/create/__init__.mojo"
        for package in $reached; do
            set -- "$@" "$(package_path "$package")"
        done
        sources_key=$(source_key "$@")
        ;;
    *)
        echo "usage: sh scripts/build.sh package|library|both [DIR], or key" >&2
        exit 2
        ;;
esac
key=$(printf '%s\n%s\n%s\n' "$kind" "$flags" "$sources_key" | hash)

build() {
    case "$kind" in
        package) mojo precompile --Werror "$root/src/create" -o "$1" ;;
        # Debug line tables, so a crash inside the library shows the file
        # and line: its machine code is the same as without them (full debug
        # info changes it, so it isn't used), for about 6 MB more.
        # shellcheck disable=SC2086 # $flags is a list of words
        library) mojo build --Werror --emit shared-lib -D CREATE_LIBRARY_BUILD $flags \
            $target --debug-level=line-tables -I "$root/src" \
            "$root/src/native/libcreate.mojo" -o "$1" ;;
    esac
}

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
