"""The run: the `Program` trait, `run` and `run_headless`, the run's state
(`Context`) and its settings (`WindowMode`, `Cursor`).
"""
from .context import Context
from .program import Program
from .window_mode import WindowMode
from .cursor import Cursor
from .run import run
from .headless import run_headless
