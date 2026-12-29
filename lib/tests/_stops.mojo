"""Tests of a call that stops the program: see lib/tests/README.md.

A stop ends the process, so a test can't catch one. Instead, the calls that
should stop are written as cases of a small program of their own, a cases
file, and `assert_stops` runs that program once for each case and reads what
it printed.
"""

from std.os import getenv
from std.reflection import call_location
from std.subprocess import run
from std.testing import assert_true


@always_inline
def assert_stops(cases: String, which: String, contains: String) raises:
    """Run case `which` of the cases file `cases`, named relative to the
    calling test file, and check that it stops the program with a message
    containing `contains`, followed by the `at` line naming the line of
    `cases` that made the call."""
    var test_file = String(call_location().file_name())
    var directory = String(
        test_file[byte = 0 : test_file.rfind("/").or_else(-1) + 1]
    )
    _assert_stops(String(directory, cases), which, contains)


def _assert_stops(cases: String, which: String, contains: String) raises:
    """`assert_stops`, with `cases` an absolute path."""
    var binary = _built(cases)
    var output = run(String("'", binary, "' ", which, " 2>&1; echo EXIT:$?"))
    var status_at = output.rfind("EXIT:").value()
    var status = String(
        String(output[byte = status_at + 5 : output.byte_length()]).strip()
    )
    var printed = String(output[byte=0:status_at])
    var name = String(
        cases[byte = cases.rfind("/").or_else(-1) + 1 : cases.byte_length()]
    )
    if status == "0":
        raise Error(
            String(
                "case ",
                which,
                " of ",
                name,
                " didn't stop the program; it printed:\n",
                printed,
            )
        )
    assert_true(
        contains in printed,
        String(
            "case ",
            which,
            " of ",
            name,
            " stopped without '",
            contains,
            "'; it printed:\n",
            printed,
        ),
    )
    assert_true(
        String("\n  at ", cases, ":") in printed,
        String(
            "case ",
            which,
            " of ",
            name,
            " stopped without naming the line of ",
            name,
            " that made the call; it printed:\n",
            printed,
        ),
    )


def _built(cases: String) raises -> String:
    """`cases` built into a program, once per test run.

    Under `pixi run test`, the program is built into the run's own
    directory against the package the run precompiled, and reused by every
    later test of the same cases file. Run by hand, it is built against the
    source each time it is asked for."""
    var name = String(
        cases[
            byte = cases.rfind("/").or_else(-1) + 1 : cases.rfind(".").value()
        ]
    )
    var logs = getenv("LOGS")
    var include: String
    var binary: String
    if logs:
        include = logs
        binary = String(logs, "/stops_", name)
        if (
            String(run(String("test -x '", binary, "' && echo yes")).strip())
            == "yes"
        ):
            return binary
    else:
        include = String(
            cases[byte = 0 : cases.rfind("/tests/").value()], "/src"
        )
        binary = String("/tmp/create-stops-", name)
    # Built for CREATE_TARGET_CPU when it names a CPU, as the tests are (see
    # lib/scripts/test.sh), so the compile cache serves every CI runner.
    var output = run(
        String(
            "mojo build --Werror",
            " ${CREATE_TARGET_CPU:+--target-cpu=$CREATE_TARGET_CPU} -I '",
            include,
            "' '",
            cases,
            "' -o '",
            binary,
            "' 2>&1; echo EXIT:$?",
        )
    )
    var status_at = output.rfind("EXIT:").value()
    if (
        String(
            String(output[byte = status_at + 5 : output.byte_length()]).strip()
        )
        != "0"
    ):
        raise Error(
            String("the cases file ", cases, " doesn't build:\n", output)
        )
    return binary
