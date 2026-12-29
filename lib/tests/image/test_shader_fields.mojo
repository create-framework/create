# Which fields a shader may have. One it may not have stops the program from
# compiling, so each is a small program of its own, built here to read the
# error. They are built at once, since each build takes a few seconds.
from std.os import getenv
from std.reflection import call_location
from std.subprocess import run
from std.testing import TestSuite, assert_equal, assert_true

from create import *


@fieldwise_init
struct _Inner(Copyable, ImplicitlyCopyable, Movable):
    var amount: Float32
    var on: Bool


@fieldwise_init
struct _Wave[speed: Float64](Copyable, ImplicitlyCopyable, Movable):
    """Holds no `Float64`, though its type's name spells one out."""

    var height: Float32


@fieldwise_init
struct _Plain(Shader):
    """A field of every kind a shader may have."""

    var number: Float32
    var count: Int
    var on: Bool
    var tone: Color32
    var center: Point32
    var offset: Vector32
    var inner: _Inner
    var weights: Array[Float32, 3]
    var inners: Array[_Inner, 2]
    var limit: Optional[Float32]
    var wave: _Wave[0.5]

    def color(self, pixel: Pixel) -> Color32:
        return self.tone


def test_plain_fields_compile() raises -> None:
    var shader = _Plain(
        1,
        2,
        True,
        Color32.RED,
        (3, 4),
        Vector32(5, 6),
        _Inner(7, False),
        [1, 2, 3],
        [_Inner(8, True), _Inner(9, False)],
        None,
        _Wave[0.5](10),
    )
    var filtered = Image.solid(1, 1, Color.BLACK).filter(shader)
    assert_equal(filtered.pixel(0, 0), Color.RED)


def _program(type: String, use: String) -> String:
    """A program whose shader has a field `held` of `type`."""
    return String(
        "from create import *\n",
        "@fieldwise_init\n",
        "struct Inner(Copyable, ImplicitlyCopyable, Movable):\n",
        "    var x: Float64\n",
        "@fieldwise_init\n",
        "struct Coloured(Copyable, ImplicitlyCopyable, Movable):\n",
        "    var tone: Color\n",
        "@fieldwise_init\n",
        "struct Refused(Shader):\n",
        "    var held: ",
        type,
        "\n    def color(self, pixel: Pixel) -> Color32:\n",
        "        return Color32.RED\n",
        "def draw(mut canvas: Canvas, image: Image, shader: Refused):\n    ",
        use,
        "\ndef main() raises:\n",
        "    var made: Optional[Refused] = None\n",
        "    var canvas = Canvas(1, 1)\n",
        "    draw(canvas, Image.solid(1, 1, Color.RED), made.value())\n",
    )


def test_other_fields_are_refused_by_name() raises -> None:
    comptime PLAIN = "must be plain values, such as a Float32 or a Color32, but"
    comptime SINGLE = "a shader calculates in Float32, but"
    comptime FILTER = "_ = image.filter(shader)"
    var cases: List[Tuple[String, String, String]] = [
        ("List[Int]", FILTER, PLAIN),
        ("String", FILTER, PLAIN),
        ("Image", FILTER, PLAIN),
        ("StaticString", FILTER, PLAIN),
        ("Pointer[Int, MutUntrackedOrigin]", FILTER, PLAIN),
        ("Array[StaticString, 2]", FILTER, PLAIN),
        ("Tuple[Float32, Float32]", FILTER, PLAIN),
        ("Float64", FILTER, SINGLE),
        ("Point", FILTER, SINGLE),
        ("Color", FILTER, SINGLE),
        ("Array[Color, 2]", FILTER, SINGLE),
        ("Optional[Color]", FILTER, SINGLE),
        ("Array[Float64, 2]", FILTER, SINGLE),
        ("Coloured", FILTER, SINGLE),
        ("Inner", FILTER, SINGLE),
        ("Array[Inner, 2]", FILTER, SINGLE),
        ("Optional[Inner]", FILTER, SINGLE),
        # The other ways in share one check.
        ("Float64", "canvas.fill(shader)", SINGLE),
    ]
    var folder = String(run("mktemp -d")).strip()
    # `pixi run test` names the folder with the package it precompiled.
    var include = getenv("LOGS")
    if not include:
        var here = String(call_location().file_name())
        include = String(here[byte = 0 : here.rfind("/tests/").value()], "/src")
    var command = String("cd '", folder, "'")
    for i in range(len(cases)):
        with open(String(folder, "/", i, ".mojo"), "w") as file:
            file.write(_program(cases[i][0], cases[i][1]))
        command += String(
            "; mojo build --emit llvm -I '",
            include,
            "' ",
            i,
            ".mojo -o ",
            i,
            ".ll > ",
            i,
            ".txt 2>&1 &",
        ).replace("; mojo", "\nmojo")
    _ = run(command + "\nwait")
    for i in range(len(cases)):
        var printed = open(String(folder, "/", i, ".txt"), "r").read()
        assert_true(
            cases[i][2] in printed and "`held`" in printed,
            String(cases[i][0], " wasn't refused by name:\n", printed),
        )
    _ = run(String("rm -r '", folder, "'"))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
