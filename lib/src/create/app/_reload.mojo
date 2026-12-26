"""Whether newer code of the running program is ready to take over.

Under `create watch`, a launcher runs each build of a program from a shared
library, one after another in one process. It names the library it runs with
`_Reload.use`, and the file that `create watch` writes each new build's path
to. A run looks at that file as it goes, and ends once it names another
library: `run` keeps the window open (`_kept_window.mojo`) and returns. The
old program's `main` then returns too, dropping the old program with its own
code. The launcher calls the new library's `main`, whose `run` takes the
window over. Nothing of the old program but the window reaches the new one.

Nothing here does anything until the launcher calls `use`. The environment
alone doesn't: a program that a watched one starts inherits it.

The state is process-wide, as the run clock is (`time/_run_clock.mojo`), since
no argument reaches from one run to the next: the program's `main` is between
them. It names no window, since the headless loops read it too.
"""

from std.ffi import _Global
from std.os import abort
from std.sys import stderr
from std.time import perf_counter_ns

from create._library import open_library

comptime _CHECK_INTERVAL_MS = 100
"""How often a run looks for newer code."""


struct _Reload(Movable):
    var announcement: String
    """The file naming the newest library; empty when nothing reloads."""
    var library: String
    """The library whose program is running."""
    var next: String
    """The library to run next, once a run has seen one announced; empty
    until then."""
    var refused: String
    """The library announced last that couldn't be opened, so that it is
    reported once; empty when there is none."""
    var checked: Int
    """When the file was last read, in `perf_counter_ns`'s nanoseconds."""

    def __init__(out self):
        self.announcement = ""
        self.library = ""
        self.next = ""
        self.refused = ""
        self.checked = 0

    def use(mut self, var library: String, *, announcement: String):
        """Say that `library`'s program is the one that runs from here on,
        until `announcement`, a file, names another."""
        self.announcement = announcement
        self.library = library^
        self.next = ""
        self.refused = ""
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
            return False  # nothing is announced yet
        if not newest or newest == self.library or newest == self.refused:
            return False
        try:
            # Opened while the running program can still go on without it.
            # The launcher opens it again to run it, which costs nothing.
            _ = open_library(newest)
        except e:
            self.refused = newest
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
