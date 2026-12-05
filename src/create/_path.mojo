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


def _file_read_error(path: String, error: Error) -> Error:
    """A read failure with the system's reason and the path at the end."""
    return _file_io_error("read", "Failed to read from file: ", path, error)


def _file_write_error(path: String, error: Error) -> Error:
    """A write failure with the system's reason and the path at the end."""
    return _file_io_error("write", "Failed to write to file: ", path, error)


def _file_io_error(
    verb: String, prefix: String, path: String, error: Error
) -> Error:
    # The standard library puts the OS reason after a fixed prefix.
    var message = String(error)
    if message.startswith(prefix):
        var reason = String(message[byte = prefix.byte_length() :]).lower()
        return Error("cannot ", verb, " the file (", reason, "): ", path)
    return Error("cannot ", verb, " the file: ", path)


def _open_file(path: String, mode: String) raises -> FileHandle:
    """`path` opened in `mode`, raising `_file_open_error`'s message.

    Open it in a `with` block, `with _open_file(path, "r") as file:`, so the
    file is closed on every path, a failed read or write included. The
    block closes it as it drops the handle, which can't raise, so a failed
    close passes unseen: a writer, whose data a failed close can lose,
    calls `file.close()` itself, inside the `try` that names the file.
    """
    try:
        return open(path, mode)
    except e:
        raise _file_open_error(path, e)


def _read_text_file(path: String) raises -> String:
    with _open_file(path, "r") as file:
        try:
            return file.read()
        except e:
            raise _file_read_error(path, e)


def _write_text_file(path: String, text: String) raises:
    with _open_file(path, "w") as file:
        try:
            file.write_all(text.as_bytes())
            file.close()
        except e:
            raise _file_write_error(path, e)
