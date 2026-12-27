"""Whether newer code of the running program is ready to take over.

Under `create watch`, a launcher runs each build of a program from a shared
library, one after another in one process (`_launcher.mojo`). `create watch`
announces a build by writing its library's path to a file. A run looks for
that file as it goes, and ends once it is there: `run` keeps the window open
(`_kept_window.mojo`) and returns. The old program's `main` then returns too,
dropping the old program with its own code. The launcher removes the file and
calls the new library's `main`, whose `run` takes the window over. Nothing of
the old program but the window reaches the new one.

The file's removal tells `create watch` that the build was taken. A program
that is stuck never looks, so `create watch` starts it again instead.

Nothing here does anything until the launcher calls `begin`. The environment
alone doesn't: a program that a watched one starts inherits it.

The state is process-wide, as the run clock is (`time/_run_clock.mojo`), since
no argument reaches from one run to the next: the program's `main` is between
them. It names no window, since the headless loops read it too.
"""

from std.ffi import _Global
from std.os import abort, remove
from std.sys import stderr
from std.time import perf_counter_ns

from create._library import open_library

comptime _CHECK_INTERVAL_MS = 100
"""How often a run looks for newer code."""


struct _Reload(Movable):
    var announcement: String
    """The file that names a newer library, once there is one; empty when
    nothing reloads."""
    var next: String
    """The library to run next, once a run has seen one announced; empty
    until then."""
    var checked: Int
    """When the file was last looked for, in `perf_counter_ns`'s
    nanoseconds."""

    def __init__(out self):
        self.announcement = ""
        self.next = ""
        self.checked = 0

    def begin(mut self, announcement: String):
        """Say that a library's program is about to run, until `announcement`,
        a file, names another."""
        self.announcement = announcement
        self.next = ""
        self.checked = 0

    def is_on(self) -> Bool:
        return Bool(self.announcement)

    def is_pending(self) -> Bool:
        """Whether the run has ended, or is to, for another library's."""
        return Bool(self.next)

    def check(mut self) -> Bool:
        """Look whether another library is announced, at most every
        `_CHECK_INTERVAL_MS`; return whether one is. One that can't be opened
        is reported, and the running program goes on."""
        if not self.is_on() or self.is_pending():
            return self.is_pending()
        var now = Int(perf_counter_ns())
        if self.checked and now - self.checked < _CHECK_INTERVAL_MS * 1_000_000:
            return False
        self.checked = now
        var newest: String
        try:
            with open(self.announcement, "r") as file:
                newest = String(file.read().strip())
        except:
            return False  # nothing is announced
        try:
            # Opened while the running program can still go on without it.
            # The launcher opens it again to run it, which costs nothing.
            _ = open_library(newest)
        except e:
            try:
                remove(self.announcement)
            except:
                pass  # announced again at the next check
            print(
                (
                    "create: could not load the new build, so the program"
                    " running goes on:"
                ),
                e,
                file=stderr,
            )
            return False
        self.next = newest
        return True


def _new_reload() -> _Reload:
    return _Reload()


comptime _RELOAD = _Global["create_reload", _new_reload]


def _reload() -> Pointer[_Reload, MutUntrackedOrigin]:
    try:
        return _RELOAD.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the reload state (", e, ")"))
