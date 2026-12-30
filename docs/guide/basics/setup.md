# Setup

There are two ways to set up your first Create project:

1. [`create-cli`](#option-1-create-cli): recommended for most users.
2. [Plain pixi](#option-2-plain-pixi): if you would rather manage the pixi project yourself.

Both need [pixi](https://pixi.sh), a tool that installs everything a project needs, Mojo and Create
included, into the project itself. This command installs pixi:

```sh
curl -fsSL https://pixi.sh/install.sh | sh
```

## Option 1: create-cli

[`create-cli`](../../../cli/README.md) creates and runs Create projects. This command installs it to
`~/.pixi/bin`:

```sh
pixi global install create-cli --channel https://prefix.dev/create-framework/create
```

Make a project and run it:

```sh
create new my-project
cd my-project
create run
```

`create new` makes a pixi project with the `mojo` and `create` packages and a `main.mojo` to start
from. Its program's struct is named after the project, `MyProject`, which is also the window's
title, split into words: "My Project". `create run` runs it from anywhere inside the project.

`create watch` runs it too, and updates it in its open window whenever you save a change. See
[Changing a program while it runs](programs.md#changing-a-program-while-it-runs).

## Option 2: plain pixi

Without `create-cli`, set up the pixi project by hand. Create it with the channels Mojo and Create
are published on (a channel is a source of packages, which pixi installs from):

```sh
pixi init my-project \
  -c https://conda.modular.com/max \
  -c https://prefix.dev/create-framework/create \
  -c conda-forge
```

Then `cd` into the project and add the `mojo` and `create` packages:

```sh
cd my-project
pixi add mojo create
```

Write `main.mojo`, then run it:

```sh
pixi run mojo run main.mojo
```

## Usage data

Create installs Modular's `max-core` package beside Mojo, to run [shaders](../drawing/shaders.md) on
the graphics card. Create itself collects nothing, but Modular says that Mojo and `max-core` may
send it usage data. To turn that off, set this in your shell:

```sh
export MODULAR_TELEMETRY_ENABLED=0
```
