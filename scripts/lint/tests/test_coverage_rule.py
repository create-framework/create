"""The rule tying each stop to a test case."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.coverage import stop_coverage, stop_subjects

LIBRARY = '''struct Random:
    @always_inline
    def int(mut self, low: Int, high: Int) -> Int:
        if high <= low:
            _stop("Random.int", "high must be more than low", call_location())
        return 0

def _check_fps(subject: StaticString, fps: Float64, at: SourceLocation):
    if fps <= 0:
        _stop(subject, String("fps must be more than 0, got ", fps), at)

struct Animation:
    def __init__(out self, fps: Float64):
        _check_fps("Animation", fps, call_location())

    def _check_recording(self, fps: Float64, at: SourceLocation):
        comptime subject = "Canvas.start_recording"
        _check_fps(subject, fps, at)

    def resize(self, fps: Float64):
        _check_fps(fps=fps, subject="Animation.resize", at=call_location())
'''
TESTS = '''def test_stops() raises:
    assert_stops("stops_math.mojo", "int", "Random.int: high must be")
    assert_stops(
        "stops_animation.mojo",
        "fps",
        "Animation: fps must be more than 0",
    )
'''


def files(tests: str = TESTS) -> list:
    return [
        file_from_text("lib/src/create/math/random.mojo", LIBRARY),
        file_from_text("lib/tests/math/test_stops.mojo", tests),
    ]


class StopCoverageTest(unittest.TestCase):
    def test_subjects_are_found_through_helpers_constants_and_keywords(self):
        self.assertEqual(
            set(stop_subjects(files())),
            {"Random.int", "Animation", "Canvas.start_recording", "Animation.resize"},
        )

    def test_a_subject_without_a_case_fails(self):
        found = [f.message for f in stop_coverage(files())]
        self.assertEqual(len(found), 2)
        self.assertIn("Animation.resize stops the program", found[0])
        self.assertIn("Canvas.start_recording stops the program", found[1])


if __name__ == "__main__":
    unittest.main()
