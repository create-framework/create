#!/bin/sh
# Offline tests: runs bin/create against a stub pixi on PATH that records how
# it is called, so argument handling, cleanup, finding the project, and error
# paths are tested in a few seconds, without the network. tests/e2e.sh tests
# against the real pixi.
#
# Tests that change the environment do it in a subshell, so the change ends
# with it, which is what SC2030 and SC2031 warn about.
# shellcheck disable=SC2030,SC2031
set -eu

create="$(cd "$(dirname "$0")/.." && pwd)/bin/create"
nl='
'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
work=$(cd "$work" && pwd -P)

# The environment the stub pixi reports for a project, $STUB_PREFIX, with
# the project template a Create package installs.
template="$work/prefix/share/create/template"
mkdir -p "$template/assets"
printf '# A template\nstruct MyApp(Program):\n    def __init__(out self, mut app: App, mut canvas: Canvas):\nrun[MyApp](title="{{name}}")\n' \
    >"$template/main.mojo"
printf 'not really a png\n' >"$template/assets/logo.png"
logo="$template/assets/logo.png"
mkdir "$work/old-create"

# The stub pixi. It appends each call to $STUB_LOG, one line with every
# argument in brackets, and fails the subcommand named by $STUB_FAIL.
mkdir "$work/bin"
cat >"$work/bin/pixi" <<'EOF'
#!/bin/sh
# Written at once, since create watch calls pixi twice at the same time.
line=$(for arg; do printf '[%s]' "$arg"; done)
printf '%s\n' "$line" >>"$STUB_LOG"
if [ "$1" = "${STUB_FAIL-}" ]; then
    echo "stub: $1 failed" >&2
    exit 1
fi
case $1 in
    --version) echo "pixi 0.78.0" ;;
    init)
        for path; do :; done
        mkdir -p -- "$path"
        printf '[workspace]\n' >"$path/pixi.toml"
        printf '.pixi/*\n' >"$path/.gitignore"
        ;;
    add) echo "stub: added" ;;
    run | exec)
        printf 'cwd=%s\n' "$(pwd -P)" >>"$STUB_LOG"
        case "$*" in
            *"printenv CONDA_PREFIX")
                printf '%s\n' "$STUB_PREFIX"
                exit
                ;;
        esac
        if [ -n "${STUB_EVENTS-}" ]; then
            # For create watch, what pixi would run does run: the stub mojo
            # and watchexec below, and the programs that mojo builds.
            if [ "$1" = exec ]; then
                # As long as pixi would take to download watchexec, up to 10 s.
                tries=0
                while [ -e "${STUB_DOWNLOAD-}" ] && [ "$tries" -lt 200 ]; do
                    tries=$((tries + 1))
                    sleep 0.05
                done
                [ "$tries" -lt 200 ] || rm "$STUB_DOWNLOAD"
            fi
            while [ "$1" != mojo ] && [ "$1" != sh ]; do shift; done
            "$@"
        fi
        ;;
    update) : >"$(dirname "$STUB_LOG")/updated" ;;
    upgrade)
        case "$*" in
            *--dry-run*)
                # Until the project is upgraded, create 0.2.0 is beyond
                # what it allows, as pixi upgrade --json reports it.
                if [ -e "$(dirname "$STUB_LOG")/upgraded" ]; then
                    printf '{\n  "version": 1,\n  "environment": {}\n}\n'
                else
                    cat <<'JSON'
{
  "version": 1,
  "environment": {
    "default": {
      "linux-64": [
        {
          "name": "create",
          "before": {
            "conda": "https://prefix.dev/create-framework/create/linux-64/create-0.1.2-hb0f4dca_0.conda",
            "size": 4663743
          },
          "after": {
            "conda": "https://prefix.dev/create-framework/create/linux-64/create-0.2.0-hb0f4dca_0.conda",
            "size": 4698441
          },
          "type": "conda",
          "explicit": true
        }
JSON
                    if [ -n "${STUB_NEWER_MOJO-}" ]; then
                        cat <<'JSON'
        ,{
          "name": "mojo",
          "before": {
            "conda": "https://conda.modular.com/max/linux-64/mojo-1.1.0-release.conda"
          },
          "after": {
            "conda": "https://conda.modular.com/max/linux-64/mojo-1.3.0-release.conda"
          },
          "type": "conda",
          "explicit": true
        }
JSON
                    fi
                    cat <<'JSON'
      ]
    }
  }
}
JSON
                fi
                ;;
            *) : >"$(dirname "$STUB_LOG")/upgraded" ;;
        esac
        ;;
    list)
        # create moves to 0.1.2 once the project is updated, and to 0.2.0
        # once it is upgraded.
        create=0.1.1
        if [ -e "$(dirname "$STUB_LOG")/updated" ]; then create=0.1.2; fi
        if [ -e "$(dirname "$STUB_LOG")/upgraded" ]; then create=0.2.0; fi
        printf 'Name    Version\ncreate  %s\nmojo    1.1.0\n' "$create"
        ;;
esac
EOF
chmod +x "$work/bin/pixi"

# A uname for a machine Create does not support.
mkdir "$work/freebsd"
cat >"$work/freebsd/uname" <<'EOF'
#!/bin/sh
case $1 in -s) echo FreeBSD ;; -m) echo amd64 ;; esac
EOF
chmod +x "$work/freebsd/uname"

PATH="$work/bin:$PATH"
STUB_LOG="$work/log"
STUB_PREFIX="$work/prefix"
export PATH STUB_LOG STUB_PREFIX
unset STUB_FAIL STUB_NEWER_MOJO NO_COLOR FORCE_COLOR

# Failures are counted in a file, so ones in subshells count too.
fail() {
    printf 'FAIL: %s\n' "$1" >&2
    echo >>"$work/failures"
}

# A fresh directory to run a test in, with an empty log.
fresh() {
    dir="$work/t$1"
    mkdir "$dir"
    cd "$dir"
    : >"$STUB_LOG"
}

# Runs create, keeping its output in $out (stdout and stderr) and its exit
# status in $status. To change the environment for a call, export in a
# subshell: an assignment before a function call, like `VAR=x run`, stays set
# after it in some shells, such as macOS's /bin/sh (bash 3.2).
run() {
    status=0
    out=$("$create" "$@" 2>&1) || status=$?
}

ok() { [ "$status" -eq 0 ] || fail "$1 (exit $status): $out"; }
fails() { [ "$status" -ne 0 ] || fail "$1 succeeded: $out"; }
says() { case $out in *"$1"*) ;; *) fail "$2: output lacks '$1': $out" ;; esac; }
logged() { grep -qF -- "$1" "$STUB_LOG" || fail "$2: pixi was not called with $1: $(cat "$STUB_LOG")"; }
not_logged() { ! grep -qF -- "$1" "$STUB_LOG" || fail "$2: pixi was called with $1"; }

# --- the top level

fresh top
run --version; ok "--version"; says "create-cli dev" "--version"
run --help; ok "--help"; says "create watch" "--help"
run; fails "no command"
run bogus; fails "an unknown command"; says "unknown command 'bogus'" "an unknown command"

# --- new

fresh new
run new demo; ok "new"
[ -f demo/main.mojo ] || fail "new: no main.mojo"
grep -qF 'struct Demo(Program)' demo/main.mojo || fail "new: the struct is not named after the project"
grep -qF 'run[Demo]()' demo/main.mojo || fail "new: run is not given the project's struct alone"
grep -qxF '/build/' demo/.gitignore || fail "new: build/ is not ignored"
cmp -s demo/assets/logo.png "$logo" || fail "new: no assets/logo.png"
logged '[--channel][https://conda.modular.com/max]' "new"
logged '[--platform][linux-64][--platform][osx-arm64]' "new"
logged '[add][--manifest-path][demo/pixi.toml][mojo][create]' "new"
logged '[run][--manifest-path][demo/pixi.toml][printenv][CONDA_PREFIX]' "new"
says "Creating new project 'demo'" "new"
says "Adding the Mojo and Create pixi packages" "new"
case $out in *"stub: added"*) fail "new: pixi's output is shown without --verbose" ;; esac
case $out in *"$(printf '\033')"*) fail "new: colour when not on a terminal" ;; esac

run new demo; fails "new over an existing project"; says "not empty" "new over an existing project"
touch file; run new file; fails "new over a file"

fresh new-verbose
run new --verbose demo; ok "new --verbose"; says "stub: added" "new --verbose"
fresh new-verbose-after
run new demo -v; ok "new with -v after the path"; says "stub: added" "new -v after the path"

fresh new-help
run new --help; ok "new --help"; says "Usage: create new" "new --help"
[ -z "$(ls -A)" ] || fail "new --help made something: $(ls -A)"
[ ! -s "$STUB_LOG" ] || fail "new --help called pixi"

fresh new-bad-args
run new --frobnicate demo; fails "new with an unknown option"; says "unknown option '--frobnicate'" "an unknown option"
run new; fails "new without a path"
run new a b; fails "new with two paths"
run new ''; fails "new with an empty path"
[ -z "$(ls -A)" ] || fail "a bad new made something: $(ls -A)"

fresh new-dash
run new -- -odd; ok "new -- -odd"
[ -f ./-odd/main.mojo ] || fail "new -- -odd: no project"

fresh new-slashes
run new demo///; ok "new with trailing slashes"
grep -qF 'struct Demo(' demo/main.mojo || fail "trailing slashes: wrong struct name"

fresh new-struct-names
# name_struct <path> <struct> [<title>]: create new <path> names the struct
# <struct>, and passes run the title <title>, or none if it is left out.
name_struct() {
    run new "$1"; ok "new $1"
    grep -qF "struct $2(Program)" "$1/main.mojo" \
        || fail "new $1: the struct is not $2: $(grep '^struct' "$1/main.mojo")"
    if [ $# -gt 2 ]; then call="run[$2](title=\"$3\")"; else call="run[$2]()"; fi
    grep -qF "$call" "$1/main.mojo" \
        || fail "new $1: run is not called as $call: $(grep 'run\[' "$1/main.mojo")"
}
name_struct my-game MyGame
name_struct 'my "odd\ project' MyOddProject
name_struct spaceGame SpaceGame
name_struct Asteroids3D Asteroids3D
name_struct 2048 App2048 "2048"
name_struct canvas CanvasApp "Canvas"
name_struct self SelfApp "Self"
name_struct my-app MyApp
name_struct __ MyApp

fresh new-old-template
# A Create release before the struct took the project's name passes the
# title as run[MyApp]("{{name}}"), and its run titles a window with the
# struct's name without spaces, so the title is always filled in.
mkdir -p "$work/old-template/share/create/template"
printf 'struct MyApp(Program):\nrun[MyApp]("{{name}}")\n' \
    >"$work/old-template/share/create/template/main.mojo"
(export STUB_PREFIX="$work/old-template"; run new space-game; ok "new with an old template")
grep -qF 'run[SpaceGame]("Space Game")' space-game/main.mojo \
    || fail "an old template's title is not filled in: $(grep 'run\[' space-game/main.mojo)"

fresh new-empty-dir
mkdir empty
run new empty; ok "new in an empty directory"; [ -f empty/main.mojo ] || fail "new empty: no main.mojo"

fresh new-dot
mkdir here && cd here
run new .; ok "new ."
[ -f main.mojo ] || fail "new .: no main.mojo"
grep -qF 'struct Here(Program)' main.mojo || fail "new .: the struct is not named after the directory"
[ -f assets/logo.png ] || fail "new .: no assets/logo.png"

fresh new-old-create
(export STUB_PREFIX="$work/old-create"; run new demo; fails "new with a Create without a template"
    says "the Create package has no project template; create new needs Create 0.3.1 or later" \
        "new with a Create without a template")
[ ! -e demo ] || fail "new with a Create without a template left demo behind"
(export STUB_FAIL=run; run new demo; fails "new when pixi run fails"
    says "could not find the Create package: pixi run failed" "new when pixi run fails")
[ ! -e demo ] || fail "new when pixi run fails left demo behind"

fresh new-fail
(export STUB_FAIL=add; run new demo; fails "new when pixi add fails"
    says "stub: add failed" "the failing pixi's output is not shown")
[ ! -e demo ] || fail "a failed new left demo behind"
mkdir empty
(export STUB_FAIL=add; run new empty; fails "new in a directory when pixi add fails")
[ -d empty ] || fail "a failed new removed a directory it did not make"
[ -z "$(ls -A empty)" ] || fail "a failed new left files in empty: $(ls -A empty)"
(export STUB_FAIL=init; run new demo; fails "new when pixi init fails")
[ ! -e demo ] || fail "a failed init left demo behind"

fresh new-platform
(PATH="$work/freebsd:$PATH"; run new demo; fails "new on FreeBSD"
    says "not on FreeBSD amd64" "the unsupported platform")
[ ! -e demo ] || fail "new on an unsupported platform made demo"

if ! PATH=/usr/bin:/bin command -v pixi >/dev/null 2>&1; then
    fresh new-no-pixi
    (PATH=/usr/bin:/bin; run new demo; fails "new without pixi"; says "pixi is not installed" "new without pixi")
fi

# --- run

fresh run
"$create" new demo >/dev/null
mkdir -p demo/src/deep
: >"$STUB_LOG"
(cd demo/src/deep && run run gpu "two words" && ok "run" && logged '[run][mojo][run][main.mojo][gpu][two words]' "run")
logged "cwd=$dir/demo" "run does not run in the project's directory"

: >"$STUB_LOG"
(cd demo && run run -- --help && ok "run -- --help" && logged '[main.mojo][--help]' "run -- --help")
(cd demo && run run --help && ok "run --help" && says "Usage: create run" "run --help")

run run; fails "run outside a project"; says "not in a Create project" "run outside a project"

# A pixi.toml without a main.mojo, like a nested workspace, is passed over.
mkdir -p demo/nested && : >demo/nested/pixi.toml
: >"$STUB_LOG"
(cd demo/nested && run run && ok "run in a nested workspace")
logged "cwd=$dir/demo" "run in a nested workspace"

# --- watch

# A stub mojo, whose program logs that it started, with the first line of the
# main.mojo it was built from and its arguments, and runs until it is stopped
# or $STUB_QUIT exists. It fails to build a main.mojo saying `broken`, and
# waits while $STUB_HOLD exists.
cat >"$work/bin/mojo" <<'EOF'
#!/bin/sh
source=$(head -n 1 main.mojo)
echo "building $source" >>"$STUB_LOG"
# What the window's title would show, in the folder above the build's own.
for output; do :; done
echo "progress $source $(cat "${output%/*/*}/newest.progress" 2>/dev/null)" >>"$STUB_LOG"
while [ -e "$STUB_HOLD" ]; do sleep 0.05; done
if [ "$source" = broken ]; then
    echo "stub: main.mojo is broken" >&2
    exit 1
fi
for output; do :; done
case "$*" in
    *create_launcher.mojo*)
        cp "$STUB_LAUNCHER" "$output"
        exit
        ;;
    *create_wrapper.mojo*)
        echo "$source" >"$output"
        exit
        ;;
esac
cat >"$output" <<PROGRAM
#!/bin/sh
trap 'echo "stopped $source" >>"\$STUB_LOG"; exit' TERM
echo "started $source \$*" >>"\$STUB_LOG"
while [ ! -e "\$STUB_QUIT" ]; do sleep 0.05; done
echo "ended $source" >>"\$STUB_LOG"
PROGRAM
chmod +x "$output"
EOF
# A stub launcher, whose libraries hold the first line of the main.mojo each was
# built from. It takes no new one while $STUB_STUCK exists.
cat >"$work/launcher" <<'EOF'
#!/bin/sh
trap 'echo "stopped launcher" >>"$STUB_LOG"; exit' TERM
echo "started launcher $*" >>"$STUB_LOG"
echo "reads $CREATE_RELOAD" >>"$STUB_LOG"
while :; do
    library=$(cat "$CREATE_RELOAD")
    rm "$CREATE_RELOAD"
    [ ! -e "$CREATE_RELOAD.progress" ] || echo "progress when running" >>"$STUB_LOG"
    program=$(cat "$library")
    echo "running $program" >>"$STUB_LOG"
    while [ ! -e "$CREATE_RELOAD" ] || [ -e "$STUB_STUCK" ]; do
        if [ -e "$STUB_QUIT" ]; then
            echo "ended $program" >>"$STUB_LOG"
            exit
        fi
        sleep 0.05
    done
done
EOF
chmod +x "$work/launcher"
# A stub watchexec, which passes on the lines written to $STUB_EVENTS.
cat >"$work/bin/watchexec" <<'EOF'
#!/bin/sh
exec cat "$STUB_EVENTS"
EOF
chmod +x "$work/bin/mojo" "$work/bin/watchexec"

# soon <text> <what>: waits until the log has <text>, for 10 seconds at most.
soon() {
    waited=0
    until grep -qF -- "$1" "$STUB_LOG"; do
        waited=$((waited + 1))
        if [ "$waited" -gt 200 ]; then
            fail "$2: no '$1' in $(cat "$STUB_LOG" "$dir/output")"
            return
        fi
        sleep 0.05
    done
}
# count <text> <n> <what>: the log has <text> on <n> lines.
count() {
    found=$(grep -cF -- "$1" "$STUB_LOG" || true)
    [ "$found" -eq "$2" ] || fail "$3: '$1' $found times, not $2: $(cat "$STUB_LOG")"
}
# soon_count <text> <n> <what>: waits until the log has <text> on <n> lines, for
# 10 seconds at most.
soon_count() {
    waited=0
    until [ "$(grep -cF -- "$1" "$STUB_LOG")" -eq "$2" ] || [ "$waited" -gt 200 ]; do
        waited=$((waited + 1))
        sleep 0.05
    done
    count "$@"
}
# save <text>: saves main.mojo with <text>, and reports the change.
save() {
    sleep 0.1
    echo "$1" >main.mojo
    echo event >&4
}
# stop_watching: stops create watch, once it has had time to wait for the next
# change: a signal that arrives just before that is noticed only after a change.
stop_watching() {
    sleep 0.5
    kill "$watcher"
}

fresh watch
"$create" new demo >/dev/null
(cd demo && run watch --help && ok "watch --help" && says "Usage: create watch" "watch --help")
(
    cd demo
    echo one >main.mojo
    STUB_EVENTS="$dir/events" STUB_HOLD="$dir/hold" STUB_QUIT="$dir/quit" TMPDIR="$dir/tmp"
    export STUB_EVENTS STUB_HOLD STUB_QUIT TMPDIR
    mkdir "$TMPDIR"
    mkfifo "$STUB_EVENTS"
    "$create" watch arg 'two words' >"$dir/output" 2>&1 &
    watcher=$!
    # Opened to read as well, so opening it never waits.
    exec 4<>"$STUB_EVENTS"

    soon "started one arg two words" "watch"
    logged '[exec][--spec][watchexec>=' "watch"
    logged '[--only-emit-events][--emit-events-to=stdio][--exts][mojo]' "watch"

    # An event with nothing saved builds nothing, and a save builds while the
    # old program runs on.
    echo event >&4
    : >"$STUB_HOLD"
    save two
    soon "building two" "watch, on a save"
    count "building one" 1 "watch, on an event without a save"
    not_logged "stopped one" "watch, during a build"

    # A save during a build is one more build, however many events it is.
    save three
    printf 'event\nevent\n' >&4
    rm "$STUB_HOLD"
    soon "started three" "watch, on a save during a build"
    logged "stopped one" "watch, after a build"
    logged "stopped two" "watch, after another build"

    # A failed build leaves the program running until one succeeds.
    save broken
    soon "building broken" "watch, on a mistake"
    save four
    soon "started four" "watch, after a mistake"
    count "building three" 1 "watch, on several events"
    awk '/^stopped three/ { stopped = NR } /^building four/ { building = NR }
        END { exit !(building < stopped) }' "$STUB_LOG" \
        || fail "watch: a failed build stopped the program: $(cat "$STUB_LOG")"
    grep -qF 'stub: main.mojo is broken' "$dir/output" || fail "watch hides the compiler's error"
    ! grep -qF 'Terminated' "$dir/output" || fail "watch shows the shell's report of a stopped program"
    grep -qF 'create: the build failed' "$dir/output" || fail "watch does not say a build failed"

    # A program that ended starts again after the next save.
    : >"$STUB_QUIT"
    soon "ended four" "watch, when the program ends"
    rm "$STUB_QUIT"
    echo unused >other.mojo
    save five
    soon "started five" "watch, after the program ended"

    # Removing a file is a change too.
    rm other.mojo
    echo event >&4
    soon "stopped five" "watch, after a file is removed"
    soon_count "started five" 2 "watch, after a file is removed"

    # So is replacing one with an older file.
    echo backup >main.mojo.old
    touch -t 200001010000 main.mojo.old
    mv main.mojo.old main.mojo
    echo event >&4
    soon "started backup" "watch, after a file is replaced with an older one"
    save five
    soon "stopped backup" "watch, on a save after an older file"
    soon_count "started five" 3 "watch, on a save after an older file"

    # Stopping it stops the program, and leaves nothing behind.
    stop_watching
    if wait "$watcher"; then fail "watch, when stopped, exits 0"; fi
    count "stopped five" 3 "watch, when stopped"
    [ -z "$(ls "$TMPDIR")" ] || fail "watch leaves files behind: $(ls "$TMPDIR")"
)

# Where Create ships its launcher, the program is reloaded in one process.
fresh watch-reload
"$create" new demo >/dev/null
mkdir -p "$work/new-create/share/create/reload"
: >"$work/new-create/share/create/reload/create_launcher.mojo"
: >"$work/new-create/share/create/reload/create_wrapper.mojo"
(
    cd demo
    echo one >main.mojo
    STUB_EVENTS="$dir/events" STUB_HOLD="$dir/hold" STUB_QUIT="$dir/quit" TMPDIR="$dir/tmp"
    STUB_PREFIX="$work/new-create" STUB_LAUNCHER="$work/launcher" STUB_STUCK="$dir/stuck"
    export STUB_EVENTS STUB_HOLD STUB_QUIT TMPDIR STUB_PREFIX STUB_LAUNCHER STUB_STUCK
    mkdir "$TMPDIR"
    mkfifo "$STUB_EVENTS"
    # In a process group of its own, as a terminal runs it.
    perl -e 'setpgrp(0, 0); exec @ARGV' \
        "$create" watch arg 'two words' >"$dir/output" 2>&1 &
    watcher=$!
    exec 4<>"$STUB_EVENTS"

    soon "running one" "watch, reloading"
    logged "started launcher arg two words" "watch, reloading"
    logged "[--emit][shared-lib][-D][CREATE_RELOAD][-I][$dir/demo][$STUB_PREFIX/share/create/reload/create_wrapper.mojo]" \
        "watch, reloading"

    grep -qF 'Press Ctrl+Shift+R' "$dir/output" || fail "watch does not name the key that starts again"

    # The launcher takes a new build, and isn't started again.
    save two
    soon "running two" "watch, reloading, on a save"

    # A failed build is not announced.
    save broken
    soon "building broken" "watch, reloading, on a mistake"
    logged "progress two building" "watch, reloading, during a build"
    not_logged "progress when running" "watch, reloading, once a build succeeds"
    # Where the launcher was told, since macOS's mktemp doesn't use $TMPDIR.
    progress=$(sed -n 's/^reads //p' "$STUB_LOG" | head -n 1).progress
    waited=0
    until [ "$(cat "$progress" 2>/dev/null)" = failed ] || [ "$waited" -gt 200 ]; do
        waited=$((waited + 1))
        sleep 0.05
    done
    [ "$waited" -le 200 ] || fail "watch does not tell the program that a build failed"
    save three
    soon "running three" "watch, reloading, after a mistake"
    not_logged "running broken" "watch, reloading, on a mistake"
    count "started launcher" 1 "watch, reloading"
    not_logged "stopped launcher" "watch, reloading"
    count "create_launcher.mojo" 1 "watch, reloading"

    # A launcher that ended is started again.
    : >"$STUB_QUIT"
    soon "ended three" "watch, reloading, when the program ends"
    rm "$STUB_QUIT"
    save four
    soon "running four" "watch, reloading, after the program ended"
    count "started launcher" 2 "watch, reloading, after the program ended"

    # So is one whose program is stuck, once it has had 5 seconds.
    : >"$STUB_STUCK"
    save five
    soon "running five" "watch, reloading, when the program is stuck"
    rm "$STUB_STUCK"
    count "stopped launcher" 1 "watch, reloading, when the program is stuck"
    count "started launcher" 3 "watch, reloading, when the program is stuck"

    # An update of Create needs a new launcher, since the one running keeps the
    # library it opened.
    mkdir -p "$STUB_PREFIX/conda-meta"
    echo updated >"$STUB_PREFIX/conda-meta/create-0.0.2-0.json"
    save six
    soon "running six" "watch, reloading, after an update"
    count "create_launcher.mojo" 2 "watch, reloading, after an update"
    count "stopped launcher" 2 "watch, reloading, after an update"
    count "started launcher" 4 "watch, reloading, after an update"
    grep -qF 'Mojo or Create was updated' "$dir/output" \
        || fail "watch does not say an update starts the program again"
    save seven
    soon "running seven" "watch, reloading, on a save after an update"
    count "create_launcher.mojo" 2 "watch, reloading, on a save after an update"
    count "started launcher" 4 "watch, reloading, on a save after an update"

    # An update during a build has both built again, with the same packages.
    count "create_wrapper.mojo" 8 "watch, reloading"
    : >"$STUB_HOLD"
    save eight
    soon "building eight" "watch, reloading, on a save before an update"
    echo 'updated again' >"$STUB_PREFIX/conda-meta/create-0.0.2-0.json"
    rm "$STUB_HOLD"
    soon "running eight" "watch, reloading, after an update during a build"
    count "create_wrapper.mojo" 10 "watch, reloading, after an update during a build"
    count "create_launcher.mojo" 3 "watch, reloading, after an update during a build"
    count "started launcher" 5 "watch, reloading, after an update during a build"

    # Closing the terminal signals every process in the group.
    sleep 0.5
    kill -s HUP -- "-$watcher"
    waited=0
    until [ -z "$(ls "$TMPDIR")" ] || [ "$waited" -gt 200 ]; do
        waited=$((waited + 1))
        sleep 0.05
    done
    if [ -n "$(ls "$TMPDIR")" ]; then
        fail "watch, reloading, goes on after the terminal closed: $(ls "$TMPDIR")"
        kill -s KILL -- "-$watcher"
    fi
    if wait "$watcher"; then fail "watch, reloading, when the terminal closes, exits 0"; fi
)

# Stopping it while pixi still downloads watchexec doesn't wait for that.
fresh watch-download
"$create" new demo >/dev/null
(
    cd demo
    echo one >main.mojo
    STUB_EVENTS="$dir/events" STUB_HOLD="$dir/hold" STUB_QUIT="$dir/quit" TMPDIR="$dir/tmp"
    STUB_DOWNLOAD="$dir/download"
    export STUB_EVENTS STUB_HOLD STUB_QUIT TMPDIR STUB_DOWNLOAD
    mkdir "$TMPDIR"
    : >"$STUB_DOWNLOAD"
    "$create" watch >"$dir/output" 2>&1 &
    watcher=$!
    soon "started one" "watch, during a download"
    stop_watching
    wait "$watcher" || true
    logged "stopped one" "watch, stopped during a download"
    [ -e "$STUB_DOWNLOAD" ] || fail "watch waited for the download"
    [ -z "$(ls "$TMPDIR")" ] || fail "watch, stopped during a download, leaves files behind"
    rm "$STUB_DOWNLOAD"
)

# --- build

fresh build
"$create" new demo >/dev/null
mkdir demo/src
: >"$STUB_LOG"
(cd demo/src && run build && ok "build" && says "Building project 'demo'" "build" \
    && says "Built $dir/demo/build/demo" "build")
logged "[run][--manifest-path][$dir/demo/pixi.toml][mojo][build][$dir/demo/main.mojo][-o][$dir/demo/build/demo]" "build"
logged "cwd=$dir/demo/src" "build does not stay in the current directory"
[ -d demo/build ] || fail "build: no build directory"

: >"$STUB_LOG"
(cd demo && run build -o app && ok "build -o app")
logged 'main.mojo][-o][app]' "build -o app"
not_logged '/build/demo]' "build -o app also gave the default output"

# --- update

fresh update
"$create" new demo >/dev/null
mkdir demo/src
: >"$STUB_LOG"
(cd demo/src && run update
    ok "update"
    says "Updating project 'demo'" "update"
    says "create 0.1.1 -> 0.1.2" "update"
    says "mojo 1.1.0 (unchanged)" "update"
    says "create 0.2.0 (release notes: https://github.com/create-framework/create/releases/tag/v0.2.0)" "update's note of a newer create"
    says "New package version available:" "update's note of a newer create"
    says "releases/tag/v0.2.0)$nl${nl}It is outside the versions pixi.toml allows." "update's note of a newer create"
    says "See its release notes for any breaking changes." "update's note of a newer create"
    says "To upgrade anyway, use: create upgrade" "update's note of a newer create"
    if printf '%s\n' "$out" | grep -q '^  mojo .*release notes'; then
        fail "update notes a newer mojo that is not out: $out"
    fi
    case $out in *"stub:"*) fail "update: pixi's output is shown without --verbose" ;; esac)
logged "[update][--manifest-path][$dir/demo/pixi.toml]" "update"
rm -f "$work/updated"
(cd demo && export STUB_NEWER_MOJO=1 && run update
    ok "update with a newer mojo and create"
    says "New package versions available:" "update's note of a newer mojo and create"
    says "  mojo 1.3.0 (release notes: https://docs.modular.com/mojo/changelog/)" "update's note of a newer mojo and create"
    says "They are outside the versions pixi.toml allows" "update's note of a newer mojo and create"
    says "See their release notes for any breaking changes." "update's note of a newer mojo and create"
    says "To upgrade anyway, use: create upgrade" "update's note of a newer mojo and create")
rm -f "$work/updated"
(cd demo && export STUB_FAIL=update && run update && fails "update when pixi update fails" \
    && says "stub: update failed" "update when pixi update fails")
(cd demo && run update --help && ok "update --help" && says "Usage: create update" "update --help")
(cd demo && run update extra && fails "update with an argument" \
    && says "unexpected argument 'extra'; see 'create update --help'" "update with an argument")
(cd demo && run update --frobnicate && fails "update with an unknown option" \
    && says "unknown option '--frobnicate'; see 'create update --help'" "update with an unknown option")
run update; fails "update outside a project"
rm -f "$work/updated"

# --- upgrade

fresh upgrade
"$create" new demo >/dev/null
mkdir demo/src
: >"$STUB_LOG"
(cd demo/src && run upgrade && ok "upgrade" && says "Upgrading project 'demo'" "upgrade" \
    && says "create 0.1.1 -> 0.2.0 (release notes: https://github.com/create-framework/create/releases/tag/v0.2.0)" "upgrade" \
    && says "mojo 1.1.0 (unchanged)" "upgrade" && says "See the release notes for any breaking changes" "upgrade")
logged "[upgrade][--manifest-path][$dir/demo/pixi.toml][mojo][create]" "upgrade"
(cd demo && run upgrade && ok "upgrade when up to date" \
    && case $out in *"See the release notes"*) fail "upgrade with nothing to upgrade points to the release notes" ;; esac)
(cd demo && run update && ok "update once upgraded" \
    && case $out in *"New package"*) fail "update notes a newer release once upgraded: $out" ;; esac)
rm -f "$work/upgraded" "$work/updated"
(cd demo && export STUB_FAIL=upgrade && run upgrade && fails "upgrade when pixi upgrade fails" \
    && says "stub: upgrade failed" "upgrade when pixi upgrade fails")
(cd demo && run upgrade --help && ok "upgrade --help" && says "Usage: create upgrade" "upgrade --help")
(cd demo && run upgrade --frobnicate && fails "upgrade with an unknown option" \
    && says "unknown option '--frobnicate'; see 'create upgrade --help'" "upgrade with an unknown option")
(cd demo && run upgrade extra && fails "upgrade with an argument")
run upgrade; fails "upgrade outside a project"

# --- doctor

fresh doctor
"$create" new demo >/dev/null
run doctor; ok "doctor outside a project"; says "not in a project" "doctor outside a project"
(cd demo && run doctor && ok "doctor" && says "create 0.1.1, mojo 1.1.0" "doctor" \
    && says "create-cli dev" "doctor")
(PATH="$work/freebsd:$PATH"; run doctor; fails "doctor on FreeBSD"; says "1 problem found." "doctor on FreeBSD")
run doctor extra; fails "doctor with an argument"; says "unexpected argument 'extra'; see 'create doctor --help'" "doctor with an argument"

# --- the output style

esc=$(printf '\033')
fresh style
"$create" new demo >/dev/null
: >"$STUB_LOG"
(cd demo && export FORCE_COLOR=1 && run update
    ok "update with FORCE_COLOR"
    says "${esc}[1;34m==>${esc}[0m ${esc}[1mUpdating project 'demo'${esc}[0m" "a step's style"
    says "${esc}[2mmojo 1.1.0 (unchanged)${esc}[0m" "an unchanged version's style"
    says "${esc}[2m0.1.1 ->${esc}[0m ${esc}[32m0.1.2${esc}[0m" "a changed version's style"
    says "${esc}[1;33mNew package version available:${esc}[0m" "a note heading's style"
    says "use: ${esc}[36mcreate upgrade${esc}[0m" "a hint's style")
rm -f "$work/updated"
(cd demo && export FORCE_COLOR=1 && run update --frobnicate
    says "${esc}[1;31mcreate:${esc}[0m unknown option '--frobnicate'; see '${esc}[36mcreate update --help${esc}[0m'" "an error's style")
(cd demo && export FORCE_COLOR=1 NO_COLOR=1 && run update
    case $out in *"$esc"*) fail "colour with NO_COLOR and FORCE_COLOR set: $out" ;; esac)
rm -f "$work/updated"
(cd demo && export FORCE_COLOR=0 && run doctor
    case $out in *"$esc"*) fail "colour with FORCE_COLOR=0: $out" ;; esac)
(export FORCE_COLOR=1 && run bogus
    says "${esc}[1mUsage:${esc}[0m" "help after an unknown command, coloured as stderr")
(cd demo && export LC_ALL=C.UTF-8 && run doctor && says "✓ platform" "doctor's marks in UTF-8")
(cd demo && export LC_ALL=C && run doctor && says "ok platform" "doctor's marks without UTF-8")

if [ -s "$work/failures" ]; then
    printf '%s failure(s)\n' "$(wc -l <"$work/failures" | tr -d ' ')" >&2
    exit 1
fi
echo "ok"
