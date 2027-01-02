"""Mistakes with a colour that don't compile. Each is a small program of its own, built here to read the
error. They are built at once, since each build takes a few seconds."""
from std.os import getenv
from std.reflection import call_location
from std.subprocess import run
from std.testing import TestSuite, assert_true


def test_a_mistake_is_refused() raises -> None:
    comptime FRACTION = "alpha is a whole number from 0 to 255: for a fraction"
    var cases: List[Tuple[String, String]] = [
        ("Color.RED.with(alpha=0.5)", FRACTION),
        ("Color32.RED.with(alpha=0.5)", FRACTION),
        ("ColorRole.PRIMARY.with(alpha=0.5)", FRACTION),
        ("Color.RED.with(red=9, alpha=0.5)", FRACTION),
        ("Color(255, 0, 0, 0.5)", FRACTION),
        ("Color(0.5, 0, 0, alpha=half)", FRACTION),
        ("Color.RED.with(alpha=half)", FRACTION),
        ("Color32.RED.with(alpha=Float32(half))", FRACTION),
        ("ColorRole.PRIMARY.with(alpha=half)", FRACTION),
    ]
    cases.append(('Color.hex("#12345")', "must have 3, 4, 6 or 8 hex digits"))
    cases.append(('Color.hex("#12345g")', "must contain only hex digits"))
    var programs = List[String]()
    for case_ in cases:
        programs.append(
            String(
                (
                    "from create import *\ndef main() raises:\n    var half ="
                    " 0.5\n    _ = half\n    print("
                ),
                case_[0],
                ")\n",
            )
        )
    var printed_by = _build(programs)
    for i in range(len(cases)):
        ref printed = printed_by[i]
        assert_true(
            cases[i][1] in printed and "EXIT:0" not in printed,
            String(cases[i][0], " wasn't refused:\n", printed),
        )


def _build(programs: List[String]) raises -> List[String]:
    """Build each of `programs`, all at once, and return what the compiler
    printed for each, then `EXIT:` and its status."""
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
            "\n(mojo build --emit llvm -I '",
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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
