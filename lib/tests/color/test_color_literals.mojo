"""Colours written out in a program that don't compile, since the compiler can
see the mistake. Each is a small program of its own, built here to read the
error. They are built at once, since each build takes a few seconds."""
from std.os import getenv
from std.reflection import call_location
from std.subprocess import run
from std.testing import TestSuite, assert_true


def test_a_mistake_written_out_is_refused() raises -> None:
    comptime FRACTION = "alpha is from 0 to 255: for a fraction from 0 to 1"
    var cases: List[Tuple[String, String]] = [
        ("Color.RED.with(alpha=0.5)", FRACTION),
        ("Color32.RED.with(alpha=0.5)", FRACTION),
        ("ColorRole.PRIMARY.with(alpha=0.5)", FRACTION),
    ]
    cases.append(('Color.hex("#12345")', "must have 3, 4, 6 or 8 hex digits"))
    cases.append(('Color.hex("#12345g")', "must contain only hex digits"))
    var programs = List[String]()
    for case_ in cases:
        programs.append(
            String(
                "from create import *\ndef main() raises:\n    print(",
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
