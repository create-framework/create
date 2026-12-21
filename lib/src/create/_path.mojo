"""Internal leaf: resolving a path a program passes against its source file,
reading and writing whole files, and listing and creating folders."""

from std.ffi import external_call, get_errno
from std.os import listdir, makedirs, remove, stat
from std.os.path import exists, realpath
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


def _file_open_error(
    path: String, error: Error, opened: Optional[String] = None
) -> Error:
    """An open failure with the system's reason and the path at the end.

    `opened` is the file actually opened, when it isn't `path`: a save opens
    its temporary file, but the message names the file being saved.
    """
    # The standard library includes the path before the OS reason.
    var message = String(error)
    var prefix = String("Failed to open file '", opened.or_else(path), "': ")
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
    """Write `text` to `path` whole or not at all, creating any missing
    folders on the way to it.

    The text goes to a temporary file beside `path`, which is flushed to the
    disk and then renamed over it. A rename within one folder replaces the
    file in one step, and the folder is flushed after it, so a crash or a
    power cut during the save leaves the old file as it was, never a
    half-written or empty one. A failed write removes the temporary file.

    A `path` that is a symbolic link saves to the file it links to, and the
    link stays. The new file keeps the old one's permissions.
    """
    var partial = _partial_file(path)
    var file: FileHandle
    try:
        file = open(partial, "w")
    except e:
        raise _file_open_error(path, e, opened=partial)
    var error: Optional[Error] = None
    try:
        file.write_all(text.as_bytes())
    except e:
        error = _file_write_error(path, e)
    if not error and not _synced(file):
        error = Error(
            "cannot write the file (", String(get_errno()).lower(), "): ", path
        )
    if not error:
        try:
            file.close()
        except e:
            error = _file_write_error(path, e)
    if error:
        _ = file^  # closed as it is dropped, before it is removed
        _remove_if_there(partial)
        raise error.take()
    _replace_with_partial(path, partial)


comptime _PARTIAL = ".partial"


def _partial_file(path: String) raises -> String:
    """The temporary file a save of `path` writes first, as
    `_write_text_file` describes: beside the file `path` names, with any
    missing folders on the way to it created. Once it is written and flushed
    to the disk, `_replace_with_partial` moves it into place."""
    var target = realpath(path) if exists(path) else path
    var folder = String(target[byte = : target.rfind("/")])
    if folder != "":
        _make_folder(folder)
    return target + _PARTIAL


def _replace_with_partial(path: String, partial: String) raises:
    """Rename `partial`, from `_partial_file(path)`, over the file it stands
    beside, giving it the old file's permissions, and flush the folder. A
    failure removes `partial` and raises, naming `path`."""
    var target = String(
        partial[byte = : partial.byte_length() - _PARTIAL.byte_length()]
    )
    try:
        if exists(target):
            _copy_permissions(target, partial)
        _rename(partial, target)
    except e:
        _remove_if_there(partial)
        raise Error("cannot replace the file (", e, "): ", path)
    _sync_folder(String(target[byte = : target.rfind("/")]))


def _sync_file(path: String, partial: String) raises:
    """Flush `partial`, a file another library wrote and closed, to the disk.
    A failure removes it and raises, naming `path`, the file being saved."""
    var synced = False
    try:
        with open(partial, "r") as handle:
            synced = (
                external_call["fsync", Int32](Int32(handle._get_raw_fd())) == 0
            )
    except:
        pass
    if not synced:
        var reason = String(get_errno()).lower()
        _remove_if_there(partial)
        raise Error("cannot write the file (", reason, "): ", path)


def _synced(file: FileHandle) -> Bool:
    """Whether an open file's data reached the disk; on `False`, `errno`
    says why."""
    return external_call["fsync", Int32](Int32(file._get_raw_fd())) == 0


def _sync_folder(folder: String):
    """Flush a folder's list of names to the disk, so a rename in it
    survives a power cut. Some file systems can't flush a folder, so a
    failure is ignored: the rename has already happened."""
    try:
        with open(folder if folder != "" else "/", "r") as handle:
            _ = external_call["fsync", Int32](Int32(handle._get_raw_fd()))
    except:
        pass


def _copy_permissions(source: String, target: String) raises:
    """Give `target` the permissions `source` has."""
    var mode = stat(source).st_mode & 0o7777
    var name = target.copy()
    var failed = external_call["chmod", Int32](
        name.as_c_string_span().ptr(), UInt32(mode)
    )
    _ = name^
    if failed != 0:
        raise Error(String(get_errno()).lower())


def _rename(source: String, target: String) raises:
    """Move `source` to `target`, replacing any file there.

    The standard library has no rename, so this calls C's. Within one folder
    it replaces `target` in one step: a reader sees the old file or the new
    one, never a mix. A failure raises the system's reason alone, such as
    `is a directory`, for the caller to name the file around it.
    """
    var source_name = source.copy()
    var target_name = target.copy()
    var failed = external_call["rename", Int32](
        source_name.as_c_string_span().ptr(),
        target_name.as_c_string_span().ptr(),
    )
    _ = source_name^
    _ = target_name^
    if failed != 0:
        raise Error(String(get_errno()).lower())


def _make_folder(folder: String) raises:
    """Create `folder` and any folders on the way to it; one that exists is
    left as it is."""
    try:
        makedirs(folder, exist_ok=True)
    except e:
        # The standard library ends its message with `Err: <reason>`.
        var message = String(e)
        var at = message.rfind("Err: ")
        if at >= 0:
            var reason = String(message[byte = at + 5 :]).lower()
            raise Error("cannot create the folder (", reason, "): ", folder)
        raise Error("cannot create the folder: ", folder)


def _remove_if_there(path: String):
    """Remove the file at `path`, ignoring a failure, for cleaning up after
    an error that is already being raised."""
    try:
        remove(path)
    except:
        pass


def _sorted_names(folder: String) raises -> List[String]:
    """The names in `folder`, in natural order (see `_precedes`).

    `listdir` returns them in whatever order the file system keeps, which
    differs between systems; this order is the same everywhere.
    """
    var names = listdir(folder)
    _sort_names(names)
    return names^


def _sort_names(mut names: List[String]):
    """Sort `names` into natural order, by insertion: a folder holds tens of
    files, not millions."""
    for i in range(1, len(names)):
        var j = i
        while j > 0 and _precedes(names[j], names[j - 1]):
            names.swap_elements(j, j - 1)
            j -= 1


def _precedes(a: String, b: String) -> Bool:
    """Whether `a` comes before `b` in natural order.

    The names are compared from the start, byte by byte, except that a run
    of digits is compared as the number it spells. So `frame_2` comes before
    `frame_10`, the order an author means, and the one zero-padding is
    usually a workaround for. Numbers that are equal but written differently,
    `7` and `007`, fall back to comparing the names as they are.
    """
    var x = a.as_bytes()
    var y = b.as_bytes()
    var i = 0
    var j = 0
    while i < len(x) and j < len(y):
        if _is_digit(x[i]) and _is_digit(y[j]):
            # Skip leading zeros, then the longer run is the bigger number,
            # and runs of one length compare digit by digit.
            while i < len(x) and x[i] == 48:
                i += 1
            while j < len(y) and y[j] == 48:
                j += 1
            var run_end_x = i
            while run_end_x < len(x) and _is_digit(x[run_end_x]):
                run_end_x += 1
            var run_end_y = j
            while run_end_y < len(y) and _is_digit(y[run_end_y]):
                run_end_y += 1
            var length_x = run_end_x - i
            var length_y = run_end_y - j
            if length_x != length_y:
                return length_x < length_y
            while i < run_end_x:
                if x[i] != y[j]:
                    return x[i] < y[j]
                i += 1
                j += 1
        else:
            if x[i] != y[j]:
                return x[i] < y[j]
            i += 1
            j += 1
    if i < len(x) or j < len(y):
        return j < len(y)  # the name that ran out first comes first
    return a < b


def _is_digit(byte: UInt8) -> Bool:
    return byte >= 48 and byte <= 57  # '0' to '9'
