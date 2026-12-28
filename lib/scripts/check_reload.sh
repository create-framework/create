#!/bin/sh
# Runs several builds of one program (lib/scripts/reload) through the launcher
# in lib/reload/, as `create watch` does, and checks what they print: each
# takes over from the one before in the same process, with the program's state
# where that is safe. It opens no window: SDL's dummy driver stands in for the
# display, and its offscreen one for the run on the GPU.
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

# build_program NAME: lib/scripts/reload with BUILD set to NAME, and what that
# build changes, as a library the launcher opens. It is named .so on macOS too,
# which opens a library whatever its name.
build_program() {
    cp -R lib/scripts/reload "$out/$1"
    change=
    case $1 in
        # Another field for the type a list of the program's holds. `still`
        # has it too, so only its missing `update` tells it from `field`.
        field | still) change='s/^    var name: String$/    var size: Int; var name: String/
            s/^        self.name = ""$/        self.size = 1; self.name = ""/' ;;
        last) change='s/^comptime SLOTS = 2$/comptime SLOTS = 3/' ;;
    esac
    [ "$1" != still ] || change="$change
        /^    def update/,/^\$/d"
    for file in build.mojo main.mojo; do
        sed -e "s/^comptime BUILD = .*/comptime BUILD = \"$1\"/" -e "$change" \
            "lib/scripts/reload/$file" > "$out/$1/$file"
    done
    mojo build --Werror --emit shared-lib -D CREATE_RELOAD \
        -I "$out" -I "$out/$1" \
        lib/reload/create_wrapper.mojo -o "$out/$1.so"
}

# All at once. Each keeps its messages until they are done.
mojo build --Werror -I "$out" lib/reload/create_launcher.mojo \
    -o "$out/launcher" > "$out/launcher.log" 2>&1 &
builds=$!
for name in first kept field still loop last; do
    build_program "$name" > "$out/$name.log" 2>&1 &
    builds="$builds $!"
done
built=true
for build in $builds; do
    wait "$build" || built=false
done
if [ "$built" = false ]; then
    cat "$out"/*.log
    echo "The launcher or the program doesn't build."
    exit 1
fi

# announce LIBRARY: name it the newest, by a rename, so that a reader never
# finds half a path.
announce() {
    echo "$1" > "$out/newest.part"
    mv "$out/newest.part" "$out/newest"
}
# wait_for TEXT [TIMES]: until the launcher has printed it on that many lines,
# one by default, or has ended.
wait_for() {
    while [ "$(grep -c "$1" "$out/output")" -lt "${2:-1}" ] \
        && kill -0 "$launcher" 2> /dev/null; do
        sleep 0.1
    done
}

# check_run DRIVER FLAG: run the builds under SDL's DRIVER, with FLAG.
check_run() {
    rm -f "$out/fails"
    announce "$out/first.so"
    : > "$out/output"
    # macOS has no `timeout`: `alarm` stops the launcher if it hangs.
    CREATE_RELOAD=$out/newest RELOAD_FAILS=$out/fails RELOAD_KEY=$out/key \
        SDL_VIDEODRIVER=$1 \
        perl -e 'alarm 30; exec @ARGV' "$out/launcher" "$2" \
        > "$out/output" 2>&1 &
    launcher=$!
    wait_for "first holds first"
    announce "$out/missing.so"
    wait_for "could not load the new build"
    # A `main` that fails before it calls `run`.
    touch "$out/fails"
    announce "$out/kept.so"
    wait_for "could not run the new build"
    rm "$out/fails"
    # As `create watch` says while it builds, for long enough to be seen.
    echo building > "$out/newest.progress"
    sleep 0.5
    rm "$out/newest.progress"
    announce "$out/kept.so"
    wait_for "kept holds"
    # Ctrl+Shift+R, which starts the code that runs again, not the first.
    touch "$out/key"
    wait_for "kept holds kept"
    # A third build, once the state was kept: the first one's code again.
    announce "$out/first.so"
    wait_for "first holds kept first"
    announce "$out/field.so"
    wait_for "field holds"
    announce "$out/still.so"
    wait_for "still starts"
    # A `main` that fails, while a program that can't keep its state runs.
    touch "$out/fails"
    announce "$out/first.so"
    wait_for "could not run the new build" 2
    rm "$out/fails"
    announce "$out/first.so"
    wait_for "first holds first$" 2
    announce "$out/loop.so"
    wait_for "loop holds loop"
    announce "$out/last.so"
    status=0
    wait "$launcher" || status=$?
    launcher=

    # How long an update took differs from run to run. The system words why it can't open a library, so that isn't compared, and
    # neither are the Vulkan driver's own warnings.
    sed -e 's/\(could not load.*goes on:\).*/\1/' \
        -e 's/^Updated in [0-9]*\.[0-9] s$/Updated in a while/' "$out/output" \
        | grep -v -e "stack trace" -e "^MESA" > "$out/printed" \
        || true
    cat > "$out/expected" <<EOF
first starts with $2 at frame 1
first holds first
create: could not load the new build, so the program running goes on:
create: could not run the new build, so the program running goes on: the build's error
kept returns
kept holds first kept
Updated in a while
first drops 2 balls
first returns
kept starts with $2 at frame 1
kept holds kept
first returns
first holds kept first
Updated
field returns
create: the program starts again: what its state holds changed: build.Ball
kept drops 2 balls
kept returns
field starts with $2 at frame 1
field holds field
still returns
create: the program starts again: it has no \`update\`
field drops 1 balls
field returns
still starts with $2 at frame 1
create: could not run the new build, so the program running goes on: the build's error
first returns
create: the program starts again: it has no \`update\`
still drops 0 balls
still returns
first starts with $2 at frame 1
first holds first
create: the program starts again: its \`main\` calls \`run\` more than once
first drops 1 balls
first returns
loop starts with $2 at frame 1
loop holds loop
last returns
create: the program starts again: what its state holds changed: main.Reloaded
loop drops 1 balls
last starts with $2 at frame 1
last holds last
last drops 1 balls
last returns
Unhandled exception caught during execution: the last build's error
EOF
    if ! diff "$out/expected" "$out/printed" || [ "$status" -ne 1 ]; then
        echo "With $2, the launcher printed something else, or ended with" \
            "$status, not 1:"
        cat "$out/output"
        exit 1
    fi
    echo "Each build took over from the one before, with $2."
}

check_run dummy --cpu
# macOS has no offscreen video driver.
[ "$(uname)" = Darwin ] || check_run offscreen --gpu
