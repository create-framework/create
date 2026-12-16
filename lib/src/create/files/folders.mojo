from std.os.path import exists, isdir

from create._path import _caller_relative, _make_folder, _sorted_names


@always_inline
def path_exists(path: String) -> Bool:
    """Whether there is a file or a folder at `path`.

    ```mojo
    if path_exists(save_path("my-game", "save.json")):
        var save = JSON.load(save_path("my-game", "save.json"))
    ```

    A relative `path` is resolved against the directory of the calling source
    file, as `Image.load`'s is.
    """
    return exists(_caller_relative(path))


@always_inline
def list_folder(path: String) raises -> List[String]:
    """The full paths of everything in a folder, in natural order.

    ```mojo
    # In `__init__`, building the `levels` field:
    var levels = List[Table]()
    for path in list_folder("levels"):
        if path.endswith(".csv"):
            levels.append(Table.load(path))
    ```

    Each path is the folder's path joined to the name, so it goes straight
    into a loader. Numbers in the names are compared by value, not character
    by character, so `level_2` comes before `level_10`. Every entry is
    listed, folders and hidden files included, so pick out the files to
    load by their extension: a system can leave files of its own in a
    folder, such as macOS's `.DS_Store`.

    A relative `path` is resolved against the directory of the calling source
    file, as `Image.load`'s is. A folder that is missing, or a path that is a
    file, raises.
    """
    try:
        return _list_folder(_caller_relative(path))
    except e:
        raise Error("list_folder: ", e)


def _list_folder(folder: String) raises -> List[String]:
    """`list_folder`, from a path already resolved."""
    if not exists(folder):
        raise Error("the folder doesn't exist: ", folder)
    if not isdir(folder):
        raise Error("the path is a file, not a folder: ", folder)
    var names: List[String]
    try:
        names = _sorted_names(folder)
    except:
        raise Error("cannot list the folder: ", folder)
    var prefix = folder if folder.endswith("/") else folder + "/"
    var paths = List[String](capacity=len(names))
    for name in names:
        paths.append(prefix + name)
    return paths^


@always_inline
def make_folder(path: String) raises:
    """Create a folder, and any folders on the way to it.

    ```mojo
    make_folder("out")  # beside this source file
    ```

    A folder that already exists is left as it is. A relative `path` is
    resolved against the directory of the calling source file, as
    `Image.load`'s is. A folder that can't be created raises, naming it and
    the system's reason.
    """
    try:
        _make_folder(_caller_relative(path))
    except e:
        raise Error("make_folder: ", e)
