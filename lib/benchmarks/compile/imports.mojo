"""Compile benchmark baseline: a program that imports Create and uses none of
it, so its build time over `empty` is the cost of the import alone. See
lib/scripts/benchmark_compile.py.
"""

from create import *


def main():
    pass
