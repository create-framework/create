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
# A package built to check it is named `create-cli-X.Y.Z-local_h…`, never the
# name the release publishes, or pixi's cache would serve it in place of the
# published package of the same version. The release workflow sets
# CREATE_RELEASE for the package it uploads.
if [ -z "${CREATE_RELEASE:-}" ]; then
    CREATE_BUILD_LABEL=local_
    export CREATE_BUILD_LABEL
fi

rattler-build build \
    --recipe cli/recipe/recipe.yaml \
    --channel conda-forge \
    --output-dir "$out"
