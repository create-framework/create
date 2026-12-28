from create._native import Slot, address, check, entry
from create._path import _caller_relative


comptime _NumberedPath = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_numbered_path`: the address of the resolved path, of the `String`
to write the numbered one into, and of the error `String`; `False`, having
written the error, if it fails."""


@always_inline
def numbered_path(path: String) raises -> String:
    """`path` with the next number added before its extension, so that a save
    to it doesn't replace an earlier one.

    ```mojo
    # In `update`, with a `sound: Sound` field:
    if app.input.just_pressed(Key.S):
        var path = numbered_path("takes/take.wav")
        self.sound.save(path)  # takes/take-0001.wav, then take-0002.wav, …
        print("Saved", path)
    ```

    **Each call gives a new number**, whether or not a file is then saved. So
    call it once for each save, and keep the path it returns to show it or to
    load the file again.

    A number has four digits, and more once it passes 9999. The first call
    for a path in a run looks in its folder for the highest number already
    there, so a new run carries on after the last one rather than starting
    again from 1. Later calls count on from there without looking again. A
    folder that doesn't exist yet starts from 1, and isn't created.

    A relative `path` is resolved against the directory of the calling source
    file, as `Image.load`'s is. The path returned is absolute, so it goes
    straight into any save, and `numbered_path(save_path("my-game",
    "notes.txt"))` numbers a file in the save folder.
    """
    # The path is resolved here, where the program's line is known; the
    # library numbers it, which a program would otherwise compile.
    var resolved = _caller_relative(path)
    var result = Slot(String())
    var error = Slot(String())
    try:
        var ok = entry[_NumberedPath, "create_numbered_path"]()(
            address(resolved), result.address(), error.address()
        )
        _ = resolved^  # passed by address only: kept alive past the call
        check(ok, error^)
    except e:
        raise Error("numbered_path: ", e)
    return result^.take()
