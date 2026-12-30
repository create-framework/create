"""Internal leaf: resolving a path a program passes against its source file,
reading and writing whole files, numbering files, and listing and creating
folders."""

from std.ffi import _Global, external_call, get_errno
from std.io import IOError
from std.os import abort, listdir, makedirs, remove, stat
from std.os.path import exists, isdir, islink, realpath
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
    var folder = String(file[byte = : file.rfind("/").or_else(-1) + 1])
    if not folder.startswith("/"):
        try:
            folder = String(cwd() / folder)
            if not folder.endswith("/"):
                folder += "/"
        except:
            pass  # without the working directory, the name stays relative
    return folder + path


def _file_open_error(path: String, error: IOError) -> Error:
    """An open failure with the system's reason and the path at the end."""
    return _file_error("open", path, error)


def _file_read_error(path: String, error: IOError) -> Error:
    """A read failure with the system's reason and the path at the end."""
    return _file_error("read", path, error)


def _file_write_error(path: String, error: IOError) -> Error:
    """A write failure with the system's reason and the path at the end."""
    return _file_error("write", path, error)


def _file_error(verb: String, path: String, error: IOError) -> Error:
    if case .some(reason) = _system_reason(error):
        return Error("cannot ", verb, " the file (", reason, "): ", path)
    return Error("cannot ", verb, " the file: ", path)


def _system_reason(error: IOError) -> Optional[String]:
    """The operating system's reason for `error`, such as `no such file or
    directory`, or `None` when the failure didn't come from it."""
    # The standard library writes `<operation> <path>: <reason> (os error N)`.
    var message = String(error)
    guard case .some(end) = message.rfind(" (os error ") else:
        return None
    var before = String(message[byte=:end])
    guard case .some(colon) = before.rfind(": ") else:
        return None
    return String(before[byte = colon + 2 :]).lower()


def _open_file(path: String, mode: String) raises -> FileHandle:
    """`path` opened in `mode`, raising `_file_open_error`'s message.

    Open it in a `with` block, `with _open_file(path, "r") as file:`, so the
    file is closed on every path, a failed read or write included. The
    block closes it as it drops the handle, which can't raise, so a failed
    close passes unseen: a writer, whose data a failed close can lose,
    calls `file^.close()` itself, which consumes the handle, inside the
    `try` that names the file.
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

    A `path` that is a symbolic link saves to the file it links to, whether or
    not that file exists yet, and the link stays. The new file keeps the old
    one's permissions.
    """
    var partial = _partial_file(path)
    var file: FileHandle
    try:
        file = open(partial.path, "w")
    except e:
        _remove_if_there(partial.path)
        raise _file_open_error(path, e)
    var error: Optional[Error] = None
    try:
        file.write_all(text.as_bytes())
    except e:
        error = _file_write_error(path, e)
    if not error and not _synced(file):
        error = Error(
            "cannot write the file (", String(get_errno()).lower(), "): ", path
        )
    if error:
        _ = file^  # closed as it is dropped, before it is removed
    else:
        try:
            file^.close()
        except e:
            error = _file_write_error(path, e)
    if error:
        _remove_if_there(partial.path)
        raise error.take()
    _replace_with_partial(path, partial)


@fieldwise_init
struct _PartialFile(Copyable):
    """The temporary file a save writes first, and the file it becomes."""

    var path: String
    """The temporary file: `target`, its name cut short when it is long, a
    random part, then `.partial`."""
    var target: String
    """The file being saved, with symbolic links followed."""


def _partial_file(path: String) raises -> _PartialFile:
    """Create the temporary file a save of `path` writes first, as
    `_write_text_file` describes: empty, beside the file `path` names, with
    any missing folders on the way to it created. Once it is written and
    flushed to the disk, `_replace_with_partial` moves it into place.

    Each save has a temporary file of its own, so two saves of one file at
    once, from two programs or two threads, never write into each other's:
    the file ends up as one of them, whole. It is never open to anyone the
    file being saved is closed to, even while it is being written.

    A `path` that can only be a folder, such as one ending in `/`, raises
    before any folder is created.
    """
    # `path` is checked itself too: following it to a folder that exists drops
    # the ending.
    var target = path
    if not _names_a_folder(path):
        target = _link_target(path)
    if _names_a_folder(target):
        raise Error("cannot open the file (is a directory): ", path)
    var slash = target.rfind("/").value()
    var folder = String(target[byte=:slash])
    if folder != "":
        _make_folder(folder)
    var partial = String(
        target[byte = : slash + 1],
        _shortened(String(target[byte = slash + 1 :])),
        ".",
        _random_name(path),
        ".partial",
    )
    _create_partial(path, partial, target)
    return _PartialFile(partial^, target^)


def _names_a_folder(path: String) -> Bool:
    """Whether the way `path` ends means it can only be a folder."""
    var name = path[byte = path.rfind("/").or_else(-1) + 1 :]
    return name == "" or name == "." or name == ".."


def _shortened(name: String) -> String:
    """`name`, or the start of a long one, so that the temporary file's name,
    which adds to it, fits wherever the file's own does."""
    var short = String()
    for character in name.codepoint_slices():
        if short.byte_length() + character.byte_length() > 100:
            break
        short += character
    return short


def _create_partial(path: String, partial: String, target: String) raises:
    """Create `partial` empty, open to no one `target` is closed to, or with
    the usual permissions when `target` doesn't exist yet. A failure raises,
    naming `path`, the file being saved."""
    var mode = 0o666
    if exists(target):
        # The owner may write it even when the old file is read-only.
        mode = (stat(target).st_mode & 0o666) | 0o600
    var name = partial.copy()
    var descriptor = external_call["creat", Int32](
        name.as_c_string_span().ptr(), UInt32(mode)
    )
    _ = name^
    if descriptor < 0:
        var reason = String(get_errno()).lower()
        raise Error("cannot open the file (", reason, "): ", path)
    _ = external_call["close", Int32](descriptor)


def _link_target(path: String) raises -> String:
    """The file a save of `path` writes: `path` itself, or what it links to
    when it is a symbolic link, even one to a file that doesn't exist yet."""
    if exists(path):
        return realpath(path)
    # `realpath` refuses a missing file, so its links are followed here, as
    # many as Linux follows before it takes them for a loop.
    var target = path
    for _ in range(41):  # the path itself, and what each of 40 links names
        if not islink(target):
            return target
        var link = _read_link(target)
        if link.startswith("/"):
            target = link
        else:
            target = (
                String(target[byte = : target.rfind("/").or_else(-1) + 1])
                + link
            )
    raise Error(
        "cannot open the file (too many levels of symbolic links): ", path
    )


def _read_link(path: String) raises -> String:
    """What the symbolic link at `path` holds, as it was written."""
    # As long as a path can be on Linux; macOS allows a quarter of it.
    var buffer = List[UInt8](length=4096, fill=0)
    var name = path.copy()
    var length = external_call["readlink", Int](
        name.as_c_string_span().ptr(), buffer.unsafe_ptr(), len(buffer)
    )
    _ = name^
    if length < 0:
        var reason = String(get_errno()).lower()
        raise Error("cannot open the file (", reason, "): ", path)
    return String(from_utf8_lossy=Span(buffer)[:length])


def _random_name(path: String) raises -> String:
    """Eight random hexadecimal digits, from the system rather than
    `std.random`, whose numbers are the same in every run. A failure raises,
    naming `path`, the file being saved."""
    var bytes = List[UInt8](length=4, fill=0)
    var failed = external_call["getentropy", Int32](
        bytes.unsafe_ptr(), len(bytes)
    )
    if failed != 0:
        var reason = String(get_errno()).lower()
        raise Error("cannot name a temporary file (", reason, "): ", path)
    var digits = "0123456789abcdef"
    var name = String()
    for byte in bytes:
        name += digits[byte=Int(byte >> 4)]
        name += digits[byte=Int(byte & 15)]
    return name


def _move_partial(partial: _PartialFile) raises:
    """Rename `partial` over the file it is for, giving it the old file's
    permissions. A failure raises the system's reason alone, as `_rename`
    does, and leaves `partial` where it is."""
    if exists(partial.target):
        _copy_permissions(partial.target, partial.path)
    _rename(partial.path, partial.target)


def _replace_with_partial(path: String, partial: _PartialFile) raises:
    """Rename `partial`, from `_partial_file(path)`, over the file it is for,
    giving it the old file's permissions, and flush the folder. A failure
    removes `partial` and raises, naming `path`."""
    try:
        _move_partial(partial)
    except e:
        _remove_if_there(partial.path)
        raise Error("cannot replace the file (", e, "): ", path)
    _sync_folder(
        String(partial.target[byte = : partial.target.rfind("/").value()])
    )


def _sync_file(path: String, partial: String) raises:
    """Flush `partial`, a file another library wrote and closed, to the disk.
    A failure removes it and raises, naming `path`, the file being saved."""
    var synced = False
    try:
        with open(partial, "r") as handle:
            synced = external_call["fsync", Int32](handle._get_raw_fd()) == 0
    except:
        pass
    if not synced:
        var reason = String(get_errno()).lower()
        _remove_if_there(partial)
        raise Error("cannot write the file (", reason, "): ", path)


def _synced(file: FileHandle) -> Bool:
    """Whether an open file's data reached the disk; on `False`, `errno`
    says why."""
    return external_call["fsync", Int32](file._get_raw_fd()) == 0


def _sync_folder(folder: String):
    """Flush a folder's list of names to the disk, so a rename in it
    survives a power cut. Some file systems can't flush a folder, so a
    failure is ignored: the rename has already happened."""
    try:
        with open(folder if folder != "" else "/", "r") as handle:
            _ = external_call["fsync", Int32](handle._get_raw_fd())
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
        if case .some(reason) = _system_reason(e):
            raise Error("cannot create the folder (", reason, "): ", folder)
        raise Error("cannot create the folder: ", folder)


def _remove_if_there(path: String):
    """Remove the file at `path`, ignoring a failure, for cleaning up after
    an error that is already being raised."""
    try:
        remove(path)
    except:
        pass


struct _FileNumbers(Movable):
    """The last number handed out for each numbered path, for the whole
    process, so two canvases saving to one name don't reuse a number. A path
    is kept under its `_real_folder` and its name, so every spelling of it
    shares one count."""

    var last: Dict[String, Int]

    def __init__(out self):
        self.last = Dict[String, Int]()


def _new_file_numbers() -> _FileNumbers:
    return _FileNumbers()


comptime _FILE_NUMBERS = _Global["create_file_numbers", _new_file_numbers]


def _numbered_path(path: String) raises -> String:
    """`path`, already resolved, with the run's next number for it added
    before the extension. Called in the library, so a program doesn't compile
    it.

    The first time a path is numbered in a run, its folder is read for the
    highest number already used; after that the count is kept here, so a
    save every frame doesn't read the folder every frame.
    """
    var slash = path.rfind("/").or_else(-1)
    var folder = String(path[byte = : slash + 1])
    var name = String(path[byte = slash + 1 :])
    var dot = name.rfind(".").or_else(-1)
    var stem = name
    var extension = String()
    if dot > 0:
        stem = String(name[byte=:dot])
        extension = String(name[byte=dot:])
    var numbers: Pointer[_FileNumbers, MutUntrackedOrigin]
    try:
        numbers = _FILE_NUMBERS.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the file numbers (", e, ")"))
    var key = _real_folder(folder) + "/" + name
    var last: Int
    if key in numbers[].last:
        last = numbers[].last[key]
    else:
        last = _highest_number(folder, stem + "-", extension)
    var number = last + 1
    numbers[].last[key] = number
    return folder + stem + "-" + String(number).ascii_rjust(4, "0") + extension


def _real_folder(folder: String) raises -> String:
    """`folder` as the one name all its spellings share, without a slash at
    the end: symbolic links, `.`, `..`, and doubled slashes are resolved.

    The part of it that doesn't exist yet is resolved as it will be once a
    save creates it, so the name stays the same when that happens.
    """
    var end = folder.byte_length()
    while end > 0 and folder.as_bytes()[end - 1] == UInt8(ord("/")):
        end -= 1
    var path = String(folder[byte=:end])
    if path == "":
        return path
    if exists(path):
        var real = realpath(path)
        return String() if real == "/" else real
    guard case .some(slash) = path.rfind("/") else:
        return path
    var parent = _real_folder(String(path[byte=:slash]))
    var name = String(path[byte = slash + 1 :])
    if name == ".":
        return parent
    if name == "..":
        return String(parent[byte = : parent.rfind("/").or_else(0)])
    return parent + "/" + name


def _highest_number(folder: String, prefix: String, extension: String) -> Int:
    """The highest number in a file in `folder` named `prefix`, digits, then
    `extension`, or 0 when there is none or the folder can't be read."""
    var entries: List[String]
    try:
        entries = listdir(folder if folder else ".")
    except:
        return 0
    var highest = 0
    for file in entries:
        if not file.startswith(prefix) or not file.endswith(extension):
            continue
        var start = prefix.byte_length()
        var end = file.byte_length() - extension.byte_length()
        # Nine digits at most, so the number can't overflow.
        if end <= start or end - start > 9:
            continue
        var number = 0
        var all_digits = True
        for byte in file.as_bytes()[start:end]:
            var digit = Int(byte) - ord("0")
            if digit < 0 or digit > 9:
                all_digits = False
                break
            number = number * 10 + digit
        if all_digits:
            highest = max(highest, number)
    return highest


def _sorted_names(folder: String) raises -> List[String]:
    """The names in `folder`, in natural order (see `_precedes`).

    `listdir` returns them in whatever order the file system keeps, which
    differs between systems; this order is the same everywhere. A folder that
    is missing or can't be read, or a path that is a file, raises, naming it.
    """
    if not exists(folder):
        raise Error("the folder doesn't exist: ", folder)
    if not isdir(folder):
        raise Error("the path is a file, not a folder: ", folder)
    var names: List[String]
    try:
        names = listdir(folder)
    except e:
        if case .some(reason) = _system_reason(e):
            raise Error("cannot list the folder (", reason, "): ", folder)
        raise Error("cannot list the folder: ", folder)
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
