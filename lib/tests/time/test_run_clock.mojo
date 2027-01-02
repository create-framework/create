from std.testing import TestSuite, assert_equal
from create.time.run_clock import RunClock
from create.time._run_clock import _set_run_clock


def test_each_clock_reads_its_own_time() raises -> None:
    _set_run_clock(1.5, 4.0)
    assert_equal(RunClock.SCALED.now(), 1.5)
    assert_equal(RunClock.REAL.now(), 4.0)
    _set_run_clock(0.0, 0.0)


def test_clock_writes_its_constant_name() raises -> None:
    assert_equal(String(RunClock.SCALED), "RunClock.SCALED")
    assert_equal(String(RunClock.REAL), "RunClock.REAL")
    assert_equal(String(RunClock(7)), "RunClock(7)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
