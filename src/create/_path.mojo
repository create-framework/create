"""Internal leaf: resolving a path a program passes against its source file."""

from std.pathlib import cwd
from std.reflection import call_location


@always_inline
def _caller_relative(path: String) -> String:
    """`path` resolved against the directory of the source file that called
    the function calling this one; an absolute path is returned as it is.

    Every public function taking a file path resolves it with this, called
    directly from its own `@always_inline` body: `call_location` sees two
    inlined calls up, past this function and the public one, to the program's
    call. So `Image.load("assets/hero.png")` called in `game/main.mojo` opens
    `game/assets/hero.png`, wherever the program is run from, and a path the
    library passes on is already absolute and not resolved twice.

    The compiler bakes the caller's path in as an absolute path, so `mojo run`
    and `mojo build` agree, and a built binary finds its files from any
    directory while they stay where they were at build time. A module found
    through a relative `-I` is the exception: the compiler names it relative
    to the directory it compiled in, so the name is taken from the working
    directory, which `mojo run` compiles in.
    """
    if path.startswith("/"):
        return path
    var file = String(call_location[inline_count=2]().file_name())
    var folder = String(file[byte = : file.rfind("/") + 1])
    if not folder.startswith("/"):
        try:
            folder = String(cwd() / folder)
            if not folder.endswith("/"):
                folder += "/"
        except:
            pass  # without the working directory, the name stays relative
    return folder + path


def _file_open_error(path: String, error: Error) -> Error:
    """An open failure with the system's reason and the path at the end."""
    # The standard library includes the path before the OS reason.
    var message = String(error)
    var prefix = String("Failed to open file '", path, "': ")
    if message.startswith(prefix):
        var reason = String(message[byte = prefix.byte_length() :]).lower()
        return Error("cannot open the file (", reason, "): ", path)
    return Error("cannot open the file: ", path)


def _read_text_file(path: String) raises -> String:
    var file: FileHandle
    try:
        file = open(path, "r")
    except e:
        raise _file_open_error(path, e)
    try:
        var text = file.read()
        file.close()
        return text^
    except:
        raise Error("cannot read the file: ", path)


def _write_text_file(path: String, text: String) raises:
    var file: FileHandle
    try:
        file = open(path, "w")
    except e:
        raise _file_open_error(path, e)
    try:
        file.write_all(text.as_bytes())
        file.close()
    except:
        raise Error("cannot write the file: ", path)
