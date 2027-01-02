"""Compile benchmark: the `time` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from create import *


def exercise() raises:
    var time = Time()
    print(
        time.delta(),
        time.elapsed(),
        time.real_delta(),
        time.real_elapsed(),
        time,
    )
    print(time.every(2), time.every(0.5, clock=RunClock.REAL))
    var now = DateTime.now()
    print(now.year, now.month, now.day, now.hour, now.minute, now.second, now)
    print(RunClock.SCALED, RunClock.REAL == RunClock.SCALED)


def main() raises:
    exercise()
