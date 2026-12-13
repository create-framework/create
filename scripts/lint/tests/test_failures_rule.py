"""The rules for how a call fails and words its message."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.failures import (
    message_wording,
    raise_subject,
    stop_call,
    stop_subject,
)

GOOD_STOP = '''struct Random:
    @always_inline
    def int(mut self, low: Int, high: Int) -> Int:
        if high <= low:
            _stop(
                "Random.int",
                String("high must be more than low, got low=", low),
                call_location(),
            )
        return self._int(low, high)
'''


def found(check, text: str, path: str = "lib/src/create/math/random.mojo") -> list:
    return [f.message for f in check([file_from_text(path, text)])]


class StopCallTest(unittest.TestCase):
    def test_an_inline_stop_naming_the_callers_line_passes(self):
        self.assertEqual(found(stop_call, GOOD_STOP), [])

    def test_a_stop_without_inline_or_location_fails_twice(self):
        text = GOOD_STOP.replace("    @always_inline\n", "").replace(
            "call_location(),", "at,"
        )
        problems = found(stop_call, text)
        self.assertEqual(len(problems), 2)
        self.assertIn("@always_inline", problems[0])
        self.assertIn("call_location()", problems[1])

    def test_an_internal_check_taking_the_location_passes(self):
        text = 'def _check(scale: Float64, at: SourceLocation):\n    _stop("Context.time_scale", "scale must be 0 or more", at)\n'
        self.assertEqual(found(stop_call, text, "lib/src/create/app/context.mojo"), [])


class StopSubjectTest(unittest.TestCase):
    def test_a_type_method_type_or_function_passes(self):
        for subject in ('"Random.int"', '"StrokeDash"', '"lerp"', "subject"):
            with self.subTest(subject):
                text = GOOD_STOP.replace('"Random.int"', subject)
                self.assertEqual(found(stop_subject, text), [])

    def test_a_subject_with_a_colon_or_words_fails(self):
        for subject in ('"Random.int:"', '"create: Random.int"', '"the random int"'):
            with self.subTest(subject):
                text = GOOD_STOP.replace('"Random.int"', subject)
                self.assertEqual(len(found(stop_subject, text)), 1)


class MessageWordingTest(unittest.TestCase):
    def test_the_guides_wording_passes(self):
        self.assertEqual(found(message_wording, GOOD_STOP), [])
        self.assertEqual(
            found(message_wording, "def f() raises:\n    raise Error('Color.hex: must have 3 digits, got \"', code, '\"')\n"),
            [],
        )

    def test_a_capital_a_full_stop_or_positive_fails(self):
        for message, expected in (
            ('"High must be more than low"', "lower case"),
            ('"high must be more than low."', "full stop"),
            ('"high must be positive"', "0 or more"),
        ):
            with self.subTest(message):
                text = GOOD_STOP.replace(
                    'String("high must be more than low, got low=", low)', message
                )
                problems = found(message_wording, text)
                self.assertEqual(len(problems), 1)
                self.assertIn(expected, problems[0])

    def test_a_raised_message_is_checked_after_its_subject(self):
        text = 'def f() raises:\n    raise Error("Image.load: Cannot decode the PNG")\n'
        self.assertIn("lower case", found(message_wording, text)[0])

    def test_a_create_prefix_fails(self):
        text = 'def f() raises:\n    raise Error("create: cannot load")\n'
        self.assertIn("create:", found(message_wording, text)[0])

    def test_runtime_diagnostics_are_left_out(self):
        text = 'def f() raises:\n    raise Error("SDL_CreateWindow failed: ", e)\n'
        self.assertEqual(found(message_wording, text, "lib/src/create/app/_window/_sdl.mojo"), [])


class RaiseSubjectTest(unittest.TestCase):
    def test_a_public_raise_with_a_subject_passes(self):
        text = 'struct Image:\n    def load(path: String) raises:\n        raise Error("Image.load: cannot open the file")\n'
        self.assertEqual(found(raise_subject, text, "lib/src/create/image/image.mojo"), [])

    def test_a_public_raise_without_one_fails(self):
        text = 'struct Image:\n    def load(path: String) raises:\n        raise Error("cannot open the file")\n'
        self.assertIn("is public", found(raise_subject, text, "lib/src/create/image/image.mojo")[0])

    def test_an_internal_raise_with_a_subject_fails(self):
        text = 'struct Image:\n    def _load(path: String) raises:\n        raise Error("Image.load: cannot open the file")\n'
        self.assertIn("is internal", found(raise_subject, text, "lib/src/create/image/image.mojo")[0])

    def test_an_internal_file_is_internal_throughout(self):
        text = 'def decode() raises:\n    raise Error("cannot decode the PNG (corrupt data)")\n'
        self.assertEqual(found(raise_subject, text, "lib/src/create/image/_png.mojo"), [])

    def test_a_reraise_adding_the_subject_passes(self):
        text = 'struct Image:\n    def load(path: String) raises:\n        try:\n            pass\n        except e:\n            raise Error("Image.load: ", e)\n'
        self.assertEqual(found(raise_subject, text, "lib/src/create/image/image.mojo"), [])


if __name__ == "__main__":
    unittest.main()
