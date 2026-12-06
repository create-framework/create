from create._path import _caller_relative, _read_text_file, _write_text_file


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
    try:
        return _read_text_file(_caller_relative(path))
    except e:
        raise Error("load_text: ", e)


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
    try:
        _write_text_file(_caller_relative(path), text)
    except e:
        raise Error("save_text: ", e)
