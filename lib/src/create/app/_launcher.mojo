"""Runs the builds of a program one after another in one process, each from a
shared library of its own: what the launcher `create watch` starts does
(`lib/reload/create_launcher.mojo`). See `_reload.mojo` for how a run makes way
for the next build.
"""

from std.os import getenv
from std.sys import stderr

from create._library import open_library
from create._native import Slot, check, entry
from ._kept_window import _kept_windows
from ._reload import _MAKES_WAY, _ProgramMain, _reload

comptime _Launch = def(Int) thin abi("C") -> Bool
"""`create_launch`: the address of an error `String`."""


def launch() raises:
    """Run the library named in the file at `CREATE_RELOAD`, then each one that
    such a file names while the one before it runs, until a program ends by
    itself. The file is removed as soon as it is read. Raise what that
    program's `main` raises.
    """
    var error = Slot(String())
    var ok = entry[_Launch, "create_launch"]()(error.address())
    check(ok, error^)


def _launch() raises:
    """`launch`, in the compiled library."""
    var announcement = getenv("CREATE_RELOAD")
    if not announcement:
        raise Error(
            "there is no program to run: start it with `create watch`, which"
            " names one in CREATE_RELOAD"
        )
    ref reload = _reload()[]
    reload.begin(announcement, "")
    # A run takes the builds that follow.
    var library: String
    try:
        library = reload.take()
    except e:
        raise Error(
            "could not read which program to run from ", announcement, ": ", e
        )
    while True:
        var program = open_library(library).get_function[_ProgramMain](
            "create_program_main"
        )
        reload.begin(announcement, library)
        var error = Slot(String())
        var ok = program(error.address())
        if not reload.is_pending():
            # Kept for this program, if it never took it over.
            _kept_windows()[].close()
            check(ok, error^)
            return
        # An error on the way out doesn't stop the next build from running.
        var message = error^.take()
        if not ok and message != _MAKES_WAY:
            print(message, file=stderr)
        library = reload.next
