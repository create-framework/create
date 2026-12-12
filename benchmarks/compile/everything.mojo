"""Compile benchmark: every package's program at once.

It calls each `use_*.mojo` program's `exercise`, so its build time is a
representative bound on what a Create program compiles: not the most a
program can compile, since a real one also instantiates Create's generics
with types of its own. See scripts/benchmark_compile.py.
"""

from use_color import exercise as use_color
from use_geometry import exercise as use_geometry
from use_math import exercise as use_math
from use_time import exercise as use_time


def main() raises:
    use_math()
    use_color()
    use_time()
    use_geometry()
