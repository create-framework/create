"""Compile benchmark: the `time` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from create import *


def exercise() raises:
    print(
        Time.delta(),
        Time.elapsed(),
        Time.real_delta(),
        Time.real_elapsed(),
    )
    var now = DateTime.now()
    print(now.year, now.month, now.day, now.hour, now.minute, now.second, now)
    print(Clock.SCALED, Clock.REAL == Clock.SCALED)


def main() raises:
    exercise()
