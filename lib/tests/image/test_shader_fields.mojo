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
    var programs = List[String]()
    for case_ in cases:
        programs.append(_program(case_[0], case_[1]))
    var printed_by = _build(programs)
    for i in range(len(cases)):
        ref printed = printed_by[i]
        assert_true(
            cases[i][2] in printed and "`held`" in printed,
            String(cases[i][0], " wasn't refused by name:\n", printed),
        )


def _build(programs: List[String], flags: String = "") raises -> List[String]:
    """Build each of `programs`, all at once, with the compiler's `flags`, and
    return what the compiler printed for each, then `EXIT:` and its status."""
    var folder = String(run("mktemp -d")).strip()
    # `pixi run test` names the folder with the package it precompiled.
    var include = getenv("LOGS")
    if not include:
        var here = String(call_location().file_name())
        include = String(here[byte = 0 : here.rfind("/tests/").value()], "/src")
    var command = String("cd '", folder, "'")
    for i in range(len(programs)):
        with open(String(folder, "/", i, ".mojo"), "w") as file:
            file.write(programs[i])
        command += String(
            "\n(mojo build --emit llvm ",
            flags,
            " -I '",
            include,
            "' ",
            i,
            ".mojo -o ",
            i,
            ".ll; echo EXIT:$?) > ",
            i,
            ".txt 2>&1 &",
        )
    _ = run(command + "\nwait")
    var printed = List[String]()
    for i in range(len(programs)):
        printed.append(open(String(folder, "/", i, ".txt"), "r").read())
    _ = run(String("rm -r '", folder, "'"))
    return printed^


def _maths(line: String, use: String = "background") -> String:
    """A program whose shader's `color` works out its red with `line`, given to
    the canvas's method `use`."""
    return String(
        "from create import *\n",
        "@fieldwise_init\n",
        "struct Maths(Shader):\n",
        "    def color(self, pixel: Pixel) -> Color32:\n",
        "        var x = pixel.local.x\n",
        "        var red = ",
        line,
        "\n        return Color32(UInt8(red * 255), 0, 0)\n",
        "def main() raises:\n",
        "    var canvas = Canvas(1, 1)\n",
        "    canvas.",
        use,
        "(Maths())\n",
    )


def test_float64_maths_is_refused_on_the_graphics_card() raises -> None:
    # Compiled for a card, which needs none here: `sm_75` is an RTX 20 series.
    var refused: List[Tuple[String, String]] = [
        ("x * Float32(sin(1))", "`sin` calculates in Float64: give it a"),
        ("x * Float32(clamp(2, 0, 1))", "`clamp` calculates in Float64"),
        ("x * Float32(ease(Easing.IN_SINE, 0.5))", "`ease` calculates in"),
        (
            "Float32(Int(Color(9).lerp(Color(5), 0.5).red)) / 255",
            "`Color.lerp` calculates in Float64: use a Color32",
        ),
        (
            "x * Float32(Vector(1, 2).magnitude())",
            "`Vector` calculates in Float64: use a Vector32",
        ),
        (
            "x * Float32(Point(1, 2).x)",
            "`Point` calculates in Float64: use a Point32",
        ),
    ]
    var programs = List[String]()
    for case_ in refused:
        programs.append(_maths(case_[0]))
    # A filter over the canvas runs on the card too.
    refused.append(refused[0])
    programs.append(_maths(refused[0][0], "filter"))
    # The same maths in `Float32`, and an image's filter, which only the CPU
    # runs.
    programs.append(_maths("x * sin(Float32(1)) + clamp(x, 0, 1)"))
    programs.append(_maths("x * Float32(sin(1))", "snapshot().filter"))
    var printed = _build(programs, "--target-accelerator sm_75")
    for i in range(len(refused)):
        assert_true(
            refused[i][1] in printed[i] and "EXIT:1" in printed[i],
            String(refused[i][0], " wasn't refused:\n", printed[i]),
        )
    for allowed in printed[len(refused) :]:
        assert_true("EXIT:0" in allowed, allowed)


def test_a_card_with_no_target_builds_for_the_cpu() raises -> None:
    # The compiler finds these cards, but can't compile for them: `sm_50` is a
    # GTX 750, and `gfx1036` is in the Ryzen 7000 processors.
    var programs: List[String] = [_maths("sin(x)")]
    for card in ["sm_50", "gfx1036"]:
        var printed = _build(programs, String("--target-accelerator ", card))
        assert_true("EXIT:0" in printed[0], printed[0])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
