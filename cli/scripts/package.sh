#!/bin/sh
# Builds the CLI's conda package with rattler-build, and runs its test, at the
# repository's version: `version` in the root pixi.toml, which the library's
# package has too.
#
#   pixi run cli-package             # build and test, into build/cli/
#   pixi run cli-package DIR         # into DIR/<platform>/ instead
set -eu

out=${1:-build/cli}
# rattler-build creates the directory but not its parents.
mkdir -p "$out"

CREATE_CLI_VERSION=$(sed -n 's/^version = "\(.*\)"$/\1/p' pixi.toml)
export CREATE_CLI_VERSION

rattler-build build \
    --recipe cli/recipe/recipe.yaml \
    --channel conda-forge \
    --output-dir "$out"
