# Releasing Create

For maintainers: how a version of Create is tagged, released on GitHub, and published as conda
packages. Contributors don't need any of this.

A release is an annotated tag `vX.Y.Z` on a commit of `main` with a GitHub release. Pushing the tag
publishes two conda packages to the prefix.dev channel
[create-framework/create](https://prefix.dev/channels/create-framework/create): `create`, the
library, and `create-cli`, the command line tool in [cli/](cli/). That channel is what the README's
`pixi add mojo create` and `pixi global install create-cli` install from.

## One version

**Both packages have the repository's version,** `version` in the root `pixi.toml`, and every
release publishes both, even when only one of them changed. A release's notes say which package
changed, such as "No changes to the command line tool".

- **The version is set in one place.** `pixi.toml`'s `version` is what both recipes build, and
  `cli/bin/create` says `VERSION="dev"` until its package build writes the version in its place.
- **The tags `cli-v0.1.0` to `cli-v0.7.0`** are the command line tool's releases from before it
  joined this repository, when it had a repository and versions of its own. The first release of
  both together is 0.8.0, since `create-cli` 0.7.0 is already on the channel.

## The packages

[lib/recipe/recipe.yaml](lib/recipe/recipe.yaml) builds the library's package from the checkout.
`pixi run check-package` (CI's `linux-x86-64-package`, `linux-aarch64-package`, and `macos-package`)
builds it with rattler-build, in its own `package` environment, and runs
[lib/recipe/test.mojo](lib/recipe/test.mojo) against the installed package. It is the only check
that sees Create as installed rather than as source. Besides the library, the package installs the
[project template](lib/examples/CONTRIBUTING.md#the-project-template) to `share/create/template`,
where the command line tool's `create new` reads it, and the
[launcher](lib/ARCHITECTURE.md#reloading-a-program) in `lib/reload/` to `share/create/reload`. Its
test checks both are there.

[cli/recipe/recipe.yaml](cli/recipe/recipe.yaml) builds the command line tool's package, which is
`noarch`: one build serves every platform. `pixi run cli-package` (CI's `linux-x86-64-cli` and
`macos-cli`) builds it into `build/cli/`, and its test runs the installed `create --version` and
`--help`.

**A local build has a name of its own.** `pixi run check-package` names its package
`create-X.Y.Z-local_h…`, and `pixi run cli-package` its `create-cli-X.Y.Z-local_h…`. Only the
release workflow, which sets `CREATE_RELEASE`, builds the names it publishes, `create-X.Y.Z-h…` and
`create-cli-X.Y.Z-h…`. pixi's cache keys packages by name, so a local build named like a release
would be installed in its place on the machine that built it.

**One Mojo minor version.** A `.mojoc` loads only on the compiler that built it, so the library's
recipe builds against `mojo-compiler` at the minor version `pixi.toml` pins, and the run requirement
allows that minor only (`upper_bound='x.x'`). Each version of `max-core`, which runs shaders on the
GPU, needs one version of the compiler. So a change of Mojo version changes `mojo` and `max-core` in
`pixi.toml`, and `mojo-compiler` and `max-core` in `lib/recipe/`, all together.

## The release workflow

[.github/workflows/release.yml](.github/workflows/release.yml) runs on a pushed `v*` tag. It fails
unless the tag names `pixi.toml`'s version. Then it builds and tests the library's package on each
platform `pixi.toml` lists (linux-64, linux-aarch64, osx-arm64) with `pixi run check-package`, and
the command line tool's once with `pixi run cli-package`. It uploads them all once every build has
passed, so a release is both packages on every platform, or nothing. Then it runs
[docs.yml](.github/workflows/docs.yml) on `main`, so the site's `/latest/` shows the release: the
documentation follows the newest `vX.Y.Z` tag, not the package channel.

The upload authenticates through trusted publishing: the channel's settings on prefix.dev name this
repository and `release.yml` as a trusted publisher for each package, so no token is stored.
Renaming the workflow file breaks that until the settings are updated.

## Steps

1. **Bump the version.** Change `version` in `pixi.toml` in a pull request, run the [macOS
   workflow](.github/workflows/macos.yml) and the [Linux aarch64
   workflow](.github/workflows/linux-aarch64.yml) on its branch (Actions → macOS → Run workflow, and
   the same for Linux aarch64), and merge it once all of them pass, `macos-package` and `macos-cli`
   included. CI builds the packages on every platform, but `ci` doesn't require the macOS jobs, so
   check they passed: the release needs them.
2. **Tag the merged commit**, taken from the remote's `main` rather than whatever is checked out
   locally, and create the GitHub release. Its notes say what changed in each package, or that one
   didn't change:
   ```bash
   git fetch origin
   git tag -a vX.Y.Z -m "Create X.Y.Z" origin/main
   git push origin vX.Y.Z
   gh release create vX.Y.Z --title "Create X.Y.Z" --verify-tag --notes-file NOTES.md
   ```
3. **Watch the release workflow** (Actions → Release). When it passes, both packages are on the
   channel and the Docs workflow is publishing the release's documentation. A failed run publishes
   nothing: fix the cause on `main`, then move the tag to the fixed commit and push it again (`git
   push --force origin vX.Y.Z`) to rerun it.
