# save_path

```mojo
def save_path(game: String, file: String) raises -> String
```

Where to keep a save file or settings: `file`, in a folder of the player's own that is named after `game`.

```mojo
# In `__init__`:
var save_file = save_path("my-game", "save.json")
if path_exists(save_file):
    var save = JSON.load(save_file)

# When the game quits:
save_text(save_path("my-game", "settings.txt"), self.settings)
```

A game that is installed often can't write beside its own files, so
saves belong in a folder kept for each user's data:

| System | Folder |
|---|---|
| Linux | `$XDG_DATA_HOME/<game>`, or `~/.local/share/<game>` without it |
| macOS | `~/Library/Application Support/<game>` |

The path returned is absolute, so it goes straight into any loader or
saver. The folder, and any folders `file` names on the way, such as
`saves/` in `"saves/slot1.json"`, are created on first use; one that
can't be created raises. Pass the same `game` every time, a fixed name
rather than the window's title, which may change.

A `game` that is empty, `.`, or `..`, or holds a `/`, stops the program,
and so does a `file` that doesn't name a file inside the folder: one that
is empty, absolute, or ends in `/`, or has a part that is empty, `.`, or
`..`.
