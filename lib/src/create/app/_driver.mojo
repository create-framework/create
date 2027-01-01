"""How the compiled library's run loops reach a program they were not
compiled with.

`run[P]` is generic over the program, so the loops it starts would be
compiled into every program, and they reach everything: the window, both
replays, the captures. They live in the compiled library instead (see
`create/_native.mojo`), which knows no `P`. So `run[P]` hands the library a
`_Driver`: the program's `__init__` and `update` as two C functions,
`_build_frame[P]` and `_update_frame[P]`, compiled into the program, and the
address of the `_Host[P]` that keeps the program between frames. The loops
call the driver where they called `P`.

An error raised by `__init__` or `update` can't unwind through C, so a
callback catches it and passes its message back, and the driver raises it
again on the library's side, from where it ends the run as before.
"""

from std.sys import is_defined

from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    at,
    check,
    layout_of,
)
from create.drawing.canvas import Canvas
from .run_settings import RunSettings
from ._layout import _Layout, _layout_of_program
from .app import App
from .program import Program

comptime _FrameCallback = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`__init__` or `update`, given the host's, the app's, the canvas's, and an
error `String`'s addresses; `False`, with the error written, if it raised."""


struct _Host[P: Program](Movable):
    """The program between frames, on the program's side."""

    var program: Optional[Self.P]

    def __init__(out self):
        self.program = None


def _build_frame[
    P: Program
](host: Int, app: Int, canvas: Int, error: Int) abi("C") -> Bool:
    try:
        at[_Host[P]](host).program = P(at[App](app), at[Canvas](canvas))
        return True
    except e:
        at[String](error) = String(e)
        return False


def _update_frame[
    P: Program
](host: Int, app: Int, canvas: Int, error: Int) abi("C") -> Bool:
    try:
        at[_Host[P]](host).program.value().update(
            at[App](app), at[Canvas](canvas)
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@fieldwise_init
struct _Driver(Movable):
    """A program's `__init__` and `update`, as the library's loops call them."""

    var host: Int
    var build_frame: _FrameCallback
    var update_frame: _FrameCallback
    var layout: Optional[_Layout]
    """How the program's state is laid out, for a reload to compare; `None` in
    a build without `-D CREATE_RELOAD`, which nothing reloads."""

    @staticmethod
    def of[P: Program](host: Int) -> _Driver:
        """Call `P`'s `__init__` and `update`, keeping the program in the
        `_Host[P]` at `host`: in a `Slot`, since the callbacks write it."""
        var layout = Optional[_Layout]()
        # Only in a build for reloading, so no other program compiles the
        # description of its types.
        comptime if is_defined["CREATE_RELOAD"]():
            layout = _layout_of_program[P]()
        return _Driver(
            host=host,
            build_frame=_build_frame[P],
            update_frame=_update_frame[P],
            layout=layout^,
        )

    def build(mut self, mut app: App, mut canvas: Canvas) raises:
        """Build the program, which draws frame 1."""
        var error = Slot(String())
        var ok = self.build_frame(
            self.host, address(app), address(canvas), error.address()
        )
        check(ok, error^)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Advance the program by a frame."""
        var error = Slot(String())
        var ok = self.update_frame(
            self.host, address(app), address(canvas), error.address()
        )
        check(ok, error^)


struct _RunSettings(Movable):
    """`run`'s and `run_headless`'s arguments, passed to the library in one,
    with the layouts the program was compiled against."""

    var title: String
    """The title of a run whose `settings` have none: the program's name."""
    var settings: RunSettings
    var window_size: Optional[Tuple[Int, Int]]
    """Headless only: the pixel size of the window it stands in for."""
    var command_line: Bool
    """Whether `run` applies the command line's flags over `settings`."""
    var layout: Int
    """`_RUN_LAYOUT` in the program, which the library
    checks against its own: a library built from other source would
    misread them."""

    def __init__(
        out self,
        title: String,
        settings: RunSettings,
        window_size: Optional[Tuple[Int, Int]] = None,
        *,
        command_line: Bool = False,
    ):
        self.title = title
        self.settings = settings
        self.window_size = window_size
        self.command_line = command_line
        self.layout = _RUN_LAYOUT

    def check_layout(self) raises:
        """Raise unless the program was compiled against this library's
        layouts."""
        if self.layout != _RUN_LAYOUT:
            raise Error(DIFFERENT_VERSION)


comptime _RUN_LAYOUT = layout_of[App, Canvas]()
"""The sizes of `App` and `Canvas`, as one number."""


comptime _Run = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_run`: the settings', the driver's, and an error `String`'s
addresses; `False`, with the error written, if the run raised."""
comptime _RunHeadless = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_run_headless`: as `_Run`, with an `Optional[Image]`'s address
before the error's, for the last frame."""
comptime _NewHeadless = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_headless_new`: the settings' and the driver's addresses, two `Int`s'
to write the run's address and its `App`'s into, and an error `String`'s. Runs
frame 1."""
comptime _StepHeadless = def(Int, Int, Int, Bool, Int) thin abi("C") -> Bool
"""`create_headless_step`: the run, the driver's address, how many frames,
whether the first one's input is in the `App` already, and an error `String`'s
address."""
comptime _HeadlessImage = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_headless_image`: the run, and an `Optional[Image]`'s and an error
`String`'s addresses."""
comptime _FreeHeadless = def(Int) thin abi("C") -> None
"""`create_headless_free`: the run."""
