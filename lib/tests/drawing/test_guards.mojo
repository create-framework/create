"""The guards a program must hold in a `with` block: a bare call doesn't
compile, since nothing would undo it. What each does inside its block is
tested with the rest of it, in `test_camera.mojo` and `test_clip.mojo`."""

from std.os import getenv
from std.subprocess import run
from std.testing import TestSuite, assert_equal, assert_true

from create import *

comptime _PROGRAM = "/tmp/create_test_guards.mojo"


def _built(call: String) raises -> String:
    """What the compiler prints building a program that makes `call`."""
    with open(_PROGRAM, "w") as file:
        file.write(
            "from create import *\n\n\ndef main() raises:\n",
            "    var canvas = Canvas(10, 10)\n    ",
            call,
            "\n    canvas.circle((0, 0), 4)\n",
        )
    # The package the run precompiled, or the source when run by hand.
    var include = getenv("LOGS") or source_path("../../src")
    return run(
        String(
            "mojo build --emit object -I '",
            include,
            "' ",
            _PROGRAM,
            " -o /tmp/create_test_guards.o 2>&1; echo EXIT:$?",
        )
    )


def test_a_guard_in_a_with_block_compiles() raises:
    var printed = _built("with canvas.overlay(): pass")
    assert_true("EXIT:0" in printed, printed)


def test_a_bare_guard_does_not_compile() raises:
    var calls: List[String] = [
        "canvas.overlay()",
        "canvas.parallax(0.5)",
        "canvas.clip(Circle((0, 0), 5))",
    ]
    for call in calls:
        var printed = _built(call)
        assert_true("EXIT:1" in printed, printed)
        assert_true("only works in a `with` block" in printed, printed)


def _returns_from_inside(mut canvas: Canvas) -> Float64:
    with canvas.parallax(0):
        with canvas.clip(Circle((0, 0), 5)):
            return canvas.camera.position.x


def test_an_early_return_closes_the_guards() raises:
    var canvas = Canvas(40, 40, antialiasing=Antialiasing.OFF)
    canvas.camera.position = Point(10, 0)
    assert_equal(_returns_from_inside(canvas), 0)
    assert_equal(canvas.camera.position, Point(10, 0))
    canvas.fill(Color.RED)
    canvas.circle((25, 0), 4)
    assert_equal(canvas.color_at((15, 0)), Color.RED, "no longer clipped")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
