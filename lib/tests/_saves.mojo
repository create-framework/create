"""What a save leaves beside the file it saves, for the tests of the savers."""

from std.os import listdir, remove
from std.os.path import exists, islink


def partial_files(path: String) raises -> List[String]:
    """The paths of the temporary files left by saves of `path`, whose name is
    100 bytes at most: a longer one is cut short in theirs."""
    var slash = path.rfind("/").or_else(-1)
    var folder = String(path[byte = : slash + 1])
    var prefix = String(path[byte = slash + 1 :], ".")
    var found = List[String]()
    if not exists(folder):
        return found^
    for name in listdir(folder):
        if name.startswith(prefix) and name.endswith(".partial"):
            found.append(folder + name)
    return found^


def remove_saved(path: String) raises:
    """Remove the file or link at `path`, if there is one, and any temporary
    files an interrupted test left beside it."""
    if exists(path) or islink(path):
        remove(path)
    for partial in partial_files(path):
        remove(partial)
