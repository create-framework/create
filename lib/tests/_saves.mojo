"""What a save leaves beside the file it saves, for the tests of the savers."""

from std.os import listdir


def partial_files(path: String) raises -> List[String]:
    """The names of the temporary files left by saves of `path`."""
    var slash = path.rfind("/")
    var prefix = String(path[byte = slash + 1 :], ".")
    var found = List[String]()
    for name in listdir(String(path[byte=:slash])):
        if name.startswith(prefix) and name.endswith(".partial"):
            found.append(name)
    return found^
