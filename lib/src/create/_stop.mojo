"""Internal leaf: stopping the program over a mistake in it."""

from std.os import abort
from std.reflection import SourceLocation


@no_inline
def _stop(subject: StaticString, message: String, at: SourceLocation):
    """Stop the program, printing `subject: message` and then the line that
    made the bad call, as lib/src/CONTRIBUTING.md's "Failures and error messages"
    describes.

    `subject` names the public call, `Random.int`, and `message` says what is
    wrong, `high must be more than low, got low=5, high=2`. `at` is the
    program's line: the public function is `@always_inline` and passes
    `call_location()` from its own body, so the location is the call in the
    program however deep the check that stops sits. Kept out of line, so a
    program holds one copy of the stop rather than one per check.
    """
    abort(String(subject, ": ", message, "\n  at ", at))
