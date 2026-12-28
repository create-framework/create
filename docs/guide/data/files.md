# Files

A program often needs files of its own: a word list, a level written as text, a folder of images, or
a save file that keeps the player's progress between runs. This page explains how to load and save
plain text, how to list, create, and check folders, where to keep save files and settings, why a
save never leaves a half-written file behind, and how Create finds a file from the path you give it.
Text with a structure of its own is easier to work with as a [table](tables.md) or as
[JSON](json.md).

## Loading and saving text

`load_text(path)` loads a whole file as a `String`, and `save_text(path, text)` saves a `String` to
a file, replacing anything that was there:

```mojo
# In `__init__`: a word list beside the program, one word a line.
var words = load_text("words.txt").split("\n")

# In `update`, with a `notes: String` field:
if Input.just_pressed(Key.S):
    save_text("notes.txt", self.notes)
```

`split("\n")` cuts the text into its lines. A file that ends with a line break gives an empty string
as its last line, so skip empty lines when that matters.

A file that is missing or can't be read raises an error, and so does a file that can't be written,
such as one in a folder the program isn't allowed to write to. The error's message names the file
and the reason, so catch it with `try` where the program can carry on without the file (see [When
something goes wrong](../basics/programs.md#when-something-goes-wrong)).

## Folders

- **`list_folder(path)`** gives everything in a folder, as a `List[String]` of full paths, so each
  one goes straight into a loader. They come in *natural order*: numbers in the names are compared
  by value, so `level_2.txt` comes before `level_10.txt`, as a person would order them. Folders and
  hidden files inside it are listed too, so pick out the files to load by their extension: a system
  can leave files of its own in a folder, such as the `.DS_Store` macOS adds. A folder that doesn't
  exist raises.
- **`make_folder(path)`** creates a folder, and any folders on the way to it. A folder that already
  exists is left as it is, so it is safe to call every time the program starts.
- **`path_exists(path)`** says whether there is a file or a folder at `path`.

```mojo
# In `__init__`, building the `levels` field: every level in the levels folder, in order.
var levels = List[Table]()
for path in list_folder("levels"):
    if path.endswith(".csv"):
        levels.append(Table.load(path))

# Saving an image into a folder that isn't there fails, so make it first.
make_folder("out")
```

## The save folder

A program finds its own files beside its source, but that is the wrong place for a save file. A game
that is installed on a player's computer often isn't allowed to write to its own folder, and a save
kept there may be lost when the game is updated. Every system keeps a folder for each user's data
instead, and `save_path(game, file)` gives a path inside it:

| System | Folder |
|---|---|
| Linux | `$XDG_DATA_HOME/<game>`, or `~/.local/share/<game>` when `XDG_DATA_HOME` isn't set |
| macOS | `~/Library/Application Support/<game>` |

```mojo
# In `__init__`: load the save from an earlier run, if there is one.
var save_file = save_path("my-game", "save.json")
if path_exists(save_file):
    var save = JSON.load(save_file)

# When the game quits:
save_text(save_path("my-game", "settings.txt"), self.settings)
```

- **The path is absolute**, so it goes straight into any loader or saver: `JSON.load`, `Table.save`,
  `save_text`, and the rest.
- **The folder is created the first time it is asked for,** along with any folders `file` names,
  such as `saves/` in `save_path("my-game", "saves/slot1.json")`. A folder that can't be created
  raises.
- **Pass the same `game` every time,** a fixed name such as `"my-game"`. The window's title would
  move the saves whenever the title changed, as it might to show the level being played.
- **The names must stay inside the folder.** A `game` that is empty, `.`, or `..`, or contains `/`,
  stops the program. So does a `file` that doesn't name a file inside the folder: one that is empty,
  absolute, or ends in `/`, or has a part that is empty, `.`, or `..`.

## Saves happen whole

**A save never leaves a half-written file.** `save_text`, `JSON.save`, `Table.save`, and
`Sound.save` first write to a temporary file beside the one they save, named after it with
`.partial` on the end, and wait until the disk holds it. Then they rename it over the old file,
which the system does in one step. So if the program crashes or the power goes out during a save,
the old file is still there, whole, and the player loses only what the save would have added. A save
that fails removes its temporary file and raises. A crash can leave the `.partial` file behind, and
the next save replaces it.

The new file keeps the old one's permissions. A save to a symbolic link saves to the file the link
points to, and leaves the link in place.

A save also creates any folders on the way to the file. (`canvas.save_image` doesn't, which is why
the example under [Folders](#folders) makes its folder first.)

## File paths

A relative path given to Create is relative to **the source file that makes the call**, not the
working directory. So an asset beside the program is named as it sits on disk, and is found wherever
the program is run from:

```mojo
# In `__init__`, in game/main.mojo: opens game/assets/player.png.
var player = Image.load("assets/player.png")
```

- **Every loader and saver works this way:** `Image.load`, `Animation.from_folder`, `Font.load`
  (both paths), `Sound.load` and `save`, `Table.load` and `save`, `JSON.load` and `save`,
  `load_text`, `save_text`, `list_folder`, `make_folder`, `path_exists`, the canvas's `save_image`,
  `save_svg`, and `start_recording`, and the window's `save_screenshot`. An absolute path is used as
  it is.
- **A call in another file** resolves against that file, as Python's `__file__` does: a helper in
  `game/enemies/spawn.mojo` loading `"sprites/bat.png"` opens `game/enemies/sprites/bat.png`.
- **Built programs:** the caller's path is baked in at compile time, so a `mojo build` binary finds
  its files from any directory, as long as they stay where they were at build time. The same goes
  for the libraries Create loads while it runs: SDL, FreeType, the image and sound decoders and
  `libcreate`, Create's own compiled part. A built program finds them in the pixi environment it was
  built in, so that environment has to stay where it is too. A module found through a relative `-I`
  is the exception for files: the compiler names it relative to the folder it was built in, so the
  binary finds its files only when run from there. Pass `-I` an absolute path instead.
- **Anything else that takes a path**, such as the standard library's `open()`, resolves against the
  working directory. Pass it `source_path("...")` to resolve the path the way Create's loaders do.
- **A path that arrives while the program runs**, such as a command-line argument or typed text, is
  meant relative to the working directory. Make it absolute first with `String(cwd() / path)`, using
  `cwd` from `std.pathlib`.
