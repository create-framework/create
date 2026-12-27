#!/bin/sh
# Runs two builds of one program (lib/scripts/reload) through the launcher in
# lib/reload/, as `create watch` does, and checks what they print: the second
# takes over from the first in the same process. It opens no window: SDL's
# dummy driver stands in for the display.
#
#   pixi run check-reload
set -eu

out=$(mktemp -d)
launcher=
stop() {
    [ -z "$launcher" ] || kill "$launcher" 2> /dev/null || true
    rm -rf "$out"
}
trap stop EXIT

# Against a precompiled package, as the tests and examples are built.
sh lib/scripts/build.sh both "$out" > /dev/null
case "$(uname)" in
    Darwin) CREATE_LIBRARY=$out/libcreate.dylib ;;
    *) CREATE_LIBRARY=$out/libcreate.so ;;
esac
export CREATE_LIBRARY

# build_program NAME: lib/scripts/reload with BUILD set to NAME, as a library
# the launcher opens. It is named .so on macOS too, which opens a library
# whatever its name.
build_program() {
    cp -R lib/scripts/reload "$out/$1"
    printf 'comptime BUILD = "%s"\n' "$1" > "$out/$1/build.mojo"
    mojo build --Werror --emit shared-lib -D CREATE_RELOAD \
        -I "$out" -I "$out/$1" \
        lib/reload/create_wrapper.mojo -o "$out/$1.so"
}

# All three at once. Each keeps its messages until they are done.
mojo build --Werror -I "$out" lib/reload/create_launcher.mojo \
    -o "$out/launcher" > "$out/launcher.log" 2>&1 & launcher_build=$!
build_program first > "$out/first.log" 2>&1 & first_build=$!
build_program second > "$out/second.log" 2>&1 & second_build=$!
built=true
for build in "$launcher_build" "$first_build" "$second_build"; do
    wait "$build" || built=false
done
if [ "$built" = false ]; then
    cat "$out/launcher.log" "$out/first.log" "$out/second.log"
    echo "The launcher or the program doesn't build."
    exit 1
fi

# announce LIBRARY: name it the newest, by a rename, so that a reader never
# finds half a path.
announce() {
    echo "$1" > "$out/newest.part"
    mv "$out/newest.part" "$out/newest"
}
# wait_for TEXT: until the launcher has printed it, or has ended.
wait_for() {
    while ! grep -q "$1" "$out/output" && kill -0 "$launcher" 2> /dev/null; do
        sleep 0.1
    done
}

announce "$out/first.so"
: > "$out/output"
# macOS has no `timeout`: `alarm` stops the launcher if it hangs.
CREATE_RELOAD=$out/newest SDL_VIDEODRIVER=dummy \
    perl -e 'alarm 30; exec @ARGV' "$out/launcher" --cpu > "$out/output" 2>&1 &
launcher=$!
wait_for "first with --cpu draws"
announce "$out/missing.so"
wait_for "could not load the new build"
announce "$out/second.so"
status=0
wait "$launcher" || status=$?
launcher=

# The system words why it can't open a library, so that isn't compared.
sed 's/\(goes on:\).*/\1/' "$out/output" | grep -v "stack trace" \
    > "$out/printed" || true
cat > "$out/expected" <<'EOF'
first describes main.Reloaded
first with --cpu starts at frame 1
first with --cpu draws
create: could not load the new build, so the program running goes on:
first with --cpu is dropped
first returns
second describes main.Reloaded
second with --cpu starts at frame 1
second with --cpu draws
second with --cpu is dropped
second returns
Unhandled exception caught during execution: the second build's error
EOF
if ! diff "$out/expected" "$out/printed" || [ "$status" -ne 1 ]; then
    echo "The launcher printed something else, or ended with $status, not 1:"
    cat "$out/output"
    exit 1
fi
echo "The second build took over from the first."
