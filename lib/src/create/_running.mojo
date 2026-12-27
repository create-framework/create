"""Internal leaf: whether a program is running.

A run starts its state from the defaults and puts back what was there when it
ends, so a setting made outside one would do nothing. The calls that change
the run check this first and stop the program instead.
"""

from std.ffi import _Global
from std.os import abort
from std.reflection import SourceLocation

from ._stop import _stop


def _new_running() -> Bool:
    return False


comptime _RUNNING = _Global["create_running", _new_running]


def _running() -> Pointer[Bool, MutUntrackedOrigin]:
    """Whether a program is running, process-wide: `app`'s `_RunScope` turns
    it on for a run and puts it back when the run ends."""
    try:
        return _RUNNING.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the run's flag (", e, ")"))


@always_inline
def _check_running(subject: StaticString, at: SourceLocation):
    """Stop the program unless a program is running: before `run` is called
    and after it returns there is no run for `subject` to change. `at` is the
    program's line, as `_stop` takes it."""
    if not _running()[]:
        _stop(
            subject,
            "needs a running program: call it in __init__ or update",
            at,
        )
