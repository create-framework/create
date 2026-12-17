# Sourced by pre-commit and CI: which checks a changed path can reach.
#
# is_inert: the paths a change may touch and still skip every check, since
# nothing here can reach a build or a test. It is an allowlist on purpose —
# pixi.toml, scripts/, fixtures, and assets look inert and are not, so any path
# not named here means the full run.
is_inert() {
    case "$1" in
        *.md | LICENSE | .gitignore | .git-blame-ignore-revs \
            | .github/ISSUE_TEMPLATE/* | .agents/* | .claude/* | .vscode/* \
            | skills-lock.json) return 0 ;;
    esac
    return 1
}

# reaches_library: a path the library's checks (the build, the tests, the
# examples, and the package) can depend on. Everything that isn't inert, apart
# from the command line tool's own folder, which the library never reads.
reaches_library() {
    is_inert "$1" && return 1
    case "$1" in
        cli/*) return 1 ;;
    esac
    return 0
}

# reaches_cli: a path the command line tool's checks can depend on: the tool
# itself, the workspace its tasks and tools come from, and the hooks and CI
# that run them. Not the library: the end-to-end test installs the newest
# Create from the channel, never this checkout's.
reaches_cli() {
    is_inert "$1" && return 1
    case "$1" in
        cli/* | pixi.toml | pixi.lock | .githooks/* | .github/workflows/ci.yml) return 0 ;;
    esac
    return 1
}
