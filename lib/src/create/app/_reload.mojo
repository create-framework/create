"""Whether newer code of the running program is ready to take over.

Under `create watch`, a launcher runs each build of a program from a shared
library, one after another in one process (`_launcher.mojo`). `create watch`
announces a build by writing its library's path to a file. A run looks for
that file as it goes, and once it is there, one of two things happens:

- **The run goes on in the new code** (`_goes_on`), with the program's state,
  when both builds are known to lay the state out alike. The run calls the new
  library's `main` with `noting` set, which makes `run` note what it is given
  and return. The run then calls the new build's `update` in place of the old
  one's.
- **The program starts again** otherwise: `run` keeps the window open
  (`_kept_window.mojo`) and returns. The old program's `main` then returns too,
  dropping the old program with its own code. The launcher calls the new
  library's `main`, whose `run` takes the window over. Nothing of the old
  program but the window reaches the new one.

The file is removed as soon as a run sees it, either way, which tells
`create watch` that the build was taken, however long the new `main` then
takes. A program that is stuck never looks, so `create watch` starts it again
instead.

`create watch` also says how the build is going, in a file beside that one: the
window's title shows it (`title_mark`), and a run that has gone on in new code
says how long the update took.

Ctrl+Shift+R starts the program again too, for an edit to `__init__`, which a
kept state never runs. The windowed loops read it (`_events.mojo`).

Nothing here does anything until the launcher calls `begin`. The environment
alone doesn't: a program that a watched one starts inherits it.

The state is process-wide, as the run's own is (`_run_state.mojo`), since
no argument reaches from one run to the next: the program's `main` is between
them. It names no window, since the headless loops read it too.
"""

from std.ffi import _Global
from std.os import abort, remove
from std.sys import stderr
from std.time import perf_counter_ns

from create._library import open_library
from create._native import Slot
from create._path import _rename
from create.time._time_state import _time
from create.app.window import _window
from ._driver import _Driver, _FrameCallback
from ._layout import _Layout
from .run_settings import RunSettings

comptime _CHECK_INTERVAL_MS = 100
"""How often a run looks for newer code."""

comptime _DOT_NS = 500_000_000
"""How long the title shows each number of dots while a build runs."""

comptime _MAKES_WAY = "the program makes way for a newer build of it"
"""What `run` raises to end a `main` that calls it again when it must not run
anything. The launcher doesn't print it."""


comptime _ProgramMain = def(Int) thin abi("C") -> Bool
"""`create_program_main`, which `lib/reload/create_wrapper.mojo` exports from
each build: runs the program's `main`, with the address of an error `String`."""


@fieldwise_init
struct _Capture(Movable):
    """What a build's `main` gave `run`, noted rather than run."""

    var build_frame: _FrameCallback
    var update_frame: _FrameCallback
    var layout: Optional[_Layout]
    var title: String
    var settings: RunSettings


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
    var library: String
    """The library whose code runs."""
    var title: String
    """The title the run going on was given."""
    var settings: RunSettings
    """The settings of the run going on, with the command line's flags."""
    var noting: Bool
    """Whether `run` is to note what it is given, rather than run it."""
    var captures: List[_Capture]
    """What `run` noted, a value for each call."""
    var is_building: Bool
    """Whether `create watch` is building the program."""
    var building_since: Int
    """When that build was first seen, in `perf_counter_ns`'s nanoseconds,
    until its code runs or it fails; 0 when none was."""
    var has_failed: Bool
    """Whether the newest build failed, or could not take over, so that the
    code that runs is older than the program's files."""
    var has_updated: Bool
    """Whether the run went on in a new build whose first frame is still to
    run."""

    def __init__(out self):
        self.announcement = ""
        self.next = ""
        self.checked = 0
        self.library = ""
        self.title = ""
        self.settings = RunSettings()
        self.noting = False
        self.captures = List[_Capture]()
        self.is_building = False
        self.building_since = 0
        self.has_failed = False
        self.has_updated = False

    def begin(mut self, announcement: String, library: String):
        """Say that `library`'s program is about to run, until `announcement`,
        a file, names another."""
        if library != self.library:
            # Another build took over. The same one, started again, leaves the
            # build going on as it is.
            self.building_since = 0
            self.has_failed = False
        self.has_updated = False
        self.announcement = announcement
        self.library = library
        self.next = ""
        self.checked = 0

    def start_again(mut self):
        """Have the program whose code runs start again, as if it had been
        announced: the run is to end."""
        self.next = self.library

    def take(self) raises -> String:
        """Take the build announced, and return its library's path. Raise when
        none is announced.

        The file is moved away before it is read, which also tells `create
        watch` that the build is taken: a build announced from then on has a
        file of its own, so it is never removed unread."""
        var taken = self.announcement + ".taken"
        _rename(self.announcement, taken)
        var library: String
        with open(taken, "r") as file:
            library = String(file.read().strip())
        remove(taken)
        return library

    def read_progress(mut self, now: Int):
        """Read how the build is going, at `now`, from the file `create watch`
        keeps beside the announcement. It holds `building` or `failed`, and is
        gone once a build succeeds."""
        var progress: String
        try:
            with open(self.announcement + ".progress", "r") as file:
                progress = String(file.read().strip())
        except:
            progress = ""
        if progress == "building":
            if not self.is_building:
                self.building_since = now
            self.is_building = True
            self.has_failed = False
            return
        self.is_building = False
        if progress == "failed":
            self.building_since = 0
            self.has_failed = True

    def title_mark(self, now: Int) -> String:
        """What the window's title ends with at `now`, to say how the build is
        going; empty when there is nothing to say."""
        if self.is_building:
            var dots = 1 + (now - self.building_since) // _DOT_NS % 3
            return String(" (building", "." * dots, ")")
        return " (build failed)" if self.has_failed else ""

    def report_update(mut self):
        """Say that the program runs on in a new build, and how long that took
        from when the build was first seen."""
        self.has_updated = False
        if self.building_since:
            var nanoseconds = Int(perf_counter_ns()) - self.building_since
            var tenths = (nanoseconds + 50_000_000) // 100_000_000
            print(
                "Updated in ",
                tenths // 10,
                ".",
                tenths % 10,
                " s",
                sep="",
                file=stderr,
            )
        else:
            print("Updated", file=stderr)
        self.building_since = 0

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
        self.read_progress(now)
        var newest: String
        try:
            newest = self.take()
        except:
            return False  # nothing is announced
        self.is_building = False
        try:
            # Opened while the running program can still go on without it.
            # The launcher opens it again to run it, which costs nothing.
            _ = open_library(newest)
        except e:
            print(
                (
                    "create: could not load the new build, so the program"
                    " running goes on:"
                ),
                e,
                file=stderr,
            )
            self.has_failed = True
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


def _capture(library: String) -> String:
    """Call the `main` of the build in `library` for what it gives `run`, into
    `_reload()`'s `captures`. Return why nothing was noted; empty when something
    was. A `main` that raises once `run` has returned doesn't matter: the
    program that it ran would have ended.

    Not a method: `main` reaches the same state through `_reload()`, which the
    compiler takes a `mut self` to rule out, so it would miss what `run` wrote.
    """
    _reload()[].captures.clear()
    _reload()[].noting = True
    var error = Slot(String())
    try:
        _ = open_library(library).get_function[_ProgramMain](
            "create_program_main"
        )(error.address())
    except e:
        error = Slot(String(e))
    _reload()[].noting = False
    if _reload()[].captures:
        return ""
    var message = error^.take()
    return message if message else "its `main` doesn't call `run`"


def _goes_on(mut driver: _Driver) -> Bool:
    """Take the build a run has seen announced. Return whether the run goes on:
    with the program's state in the new code, when that is safe, or in the old
    code when the new build's `main` fails before it calls `run`. `False` when
    the program has to start again, and the run is to end; the reason is
    printed."""
    ref reload = _reload()[]
    if not driver.layout:
        return False  # not built for reloading
    # Before any reason to start again, which would end the running program for
    # a build that can't take its place.
    var failure = _capture(reload.next)
    if failure:
        print(
            (
                "create: could not run the new build, so the program running"
                " goes on:"
            ),
            failure,
            file=stderr,
        )
        reload.next = ""
        reload.has_failed = True
        return True
    if _time()[]._still:
        return _start_again("it has no `update`")
    if driver.layout.value().unknown:
        return _start_again(_unknown(driver.layout.value()))
    if len(reload.captures) > 1:
        return _start_again("its `main` calls `run` more than once")
    var new = reload.captures.pop()
    if not new.layout:
        return False
    if new.layout.value().unknown:
        return _start_again(_unknown(new.layout.value()))
    var type = driver.layout.value().difference(new.layout.value())
    if type:
        return _start_again(String("what its state holds changed: ", type))
    var setting = reload.settings._changed(new.settings)
    if setting:
        return _start_again(String("`run` is given another `", setting, "`"))
    driver.build_frame = new.build_frame
    driver.update_frame = new.update_frame
    if new.title != reload.title:
        _window()[].set_title(new.title)
        reload.title = new.title
    reload.library = reload.next
    reload.next = ""
    reload.has_failed = False
    reload.has_updated = True
    return True


def _lost_update(still: Bool) -> Bool:
    """Whether the run went on in a build that no longer has an `update`, which
    shows only once it is called: `still` is what the frame then says. The
    program starts again, since a still picture is what `__init__` draws, and
    the run is to end. Called after every frame, so it also reports an update
    once the new code's first frame has run."""
    ref reload = _reload()[]
    if not still or _time()[]._still:
        if reload.has_updated:
            reload.report_update()
        return False
    reload.start_again()
    return not _start_again("it has no `update`")


def _start_again(reason: String) -> Bool:
    print("create: the program starts again:", reason, file=stderr)
    return False


def _unknown(layout: _Layout) -> String:
    return String(
        "`",
        layout.unknown,
        "` is of a type that can't be compared with the new build's",
    )
