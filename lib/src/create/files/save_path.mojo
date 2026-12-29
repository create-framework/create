from std.os import getenv
from std.reflection import SourceLocation, call_location
from std.sys.info import CompilationTarget

from create._path import _make_folder
from create._stop import _stop


@always_inline
def save_path(game: String, file: String) raises -> String:
    """Where to keep a save file or settings: `file`, in a folder of the
    player's own that is named after `game`.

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
    """
    _check_names(game, file, call_location())
    try:
        return _save_path(game, file)
    except e:
        raise Error("save_path: ", e)


def _save_path(game: String, file: String) raises -> String:
    """`save_path`, from names already checked."""
    var path = String(_data_folder(), "/", game, "/", file)
    _make_folder(String(path[byte = : path.rfind("/").value()]))
    return path^


def _data_folder() raises -> String:
    """The folder each user's application data is kept in."""
    comptime if CompilationTarget.is_macos():
        return _home() + "/Library/Application Support"
    else:
        # The XDG spec says to ignore a relative XDG_DATA_HOME.
        var data_home = getenv("XDG_DATA_HOME")
        if data_home.startswith("/"):
            return data_home^
        return _home() + "/.local/share"


def _home() raises -> String:
    var home = getenv("HOME")
    if home == "":
        raise Error("cannot find the home folder: HOME is not set")
    if not home.startswith("/"):
        raise Error(
            "cannot find the home folder: HOME is not an absolute path: ", home
        )
    return home^


@always_inline
def _check_names(game: String, file: String, at: SourceLocation):
    """Stop the program unless `game` names one folder and `file` a path
    inside it."""
    if game == "" or game == "." or game == ".." or "/" in game:
        _stop(
            "save_path",
            String(
                (
                    'game must be a folder name, not empty, "." or "..", and'
                    ' without "/", got "'
                ),
                game,
                '"',
            ),
            at,
        )
    # A leading or trailing `/`, or a doubled one, leaves an empty part.
    var inside = True
    for part in file.split("/"):
        if part == "" or part == "." or part == "..":
            inside = False
    if not inside:
        _stop(
            "save_path",
            String(
                (
                    "file must be a relative path to a file, its parts"
                    ' separated by single "/" and none of them "." or "..",'
                    ' got "'
                ),
                file,
                '"',
            ),
            at,
        )
