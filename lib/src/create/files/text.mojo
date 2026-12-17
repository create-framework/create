from create._native import Slot, address, check, entry
from create._path import _caller_relative


comptime _LoadText = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_load_text`: the address of the resolved path, of the `String`
to read the file into, and of the error `String`; `False`, having written
the error, if the file can't be read."""

comptime _SaveText = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_save_text`: the address of the resolved path, of the text, and
of the error `String`; `False`, having written the error, if the file
can't be written."""


@always_inline
def load_text(path: String) raises -> String:
    """Load a text file whole, such as a word list or a level written as text.

    ```mojo
    var words = load_text("words.txt").split("\\n")
    ```

    A relative `path` is resolved against the directory of the calling source
    file, as `Image.load`'s is. A file that is missing or can't be read
    raises, naming the file.
    """
    # The path is resolved here, where the program's line is known; the
    # library reads the file, which a program would otherwise compile.
    var resolved = _caller_relative(path)
    var text = Slot(String())
    var error = Slot(String())
    try:
        var ok = entry[_LoadText, "create_load_text"]()(
            address(resolved), text.address(), error.address()
        )
        _ = resolved^  # passed by address only: kept alive past the call
        check(ok, error^)
    except e:
        raise Error("load_text: ", e)
    return text^.take()


@always_inline
def save_text(path: String, text: String) raises:
    """Save `text` to a file, replacing anything there.

    ```mojo
    save_text(save_path("my-game", "settings.txt"), self.settings)
    ```

    The save happens whole or not at all: the text is written to a temporary
    file beside `path`, which then replaces the old file in one step. So a
    crash or a power cut during the save leaves the old file as it was, never
    a half-written one. A missing folder on the way is created.

    A relative `path` is resolved against the directory of the calling source
    file, as `Image.load`'s is. A file that can't be written raises, naming
    the file.
    """
    var resolved = _caller_relative(path)
    var error = Slot(String())
    try:
        var ok = entry[_SaveText, "create_save_text"]()(
            address(resolved), address(text), error.address()
        )
        _ = resolved^  # passed by address only: kept alive past the call
        check(ok, error^)
    except e:
        raise Error("save_text: ", e)
