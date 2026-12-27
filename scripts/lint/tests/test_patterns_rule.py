"""The Mojo parser, and the rules for library loading, canvas pointers, and
file paths."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.mojo import functions, is_public, is_public_file
from scripts.lint.rules.patterns import (
    canvas_pointer,
    library_calls_twin,
    load_library,
    path_functions,
)

LOADER = '''struct Image:
    @staticmethod
    @always_inline
    def load(
        path: String,
    ) raises -> Image:
        """Load an image."""
        return Image._load(_caller_relative(path))

    @staticmethod
    def _load(path: String) raises -> Image:
        return Image()
'''


def messages(check, *files) -> list:
    return [f.message for f in check([file_from_text(p, t) for p, t in files])]


class MojoTest(unittest.TestCase):
    def test_functions_carry_their_struct_decorators_and_parameters(self):
        load, twin = functions(LOADER)
        self.assertEqual((load.name, load.line, load.owner), ("load", 4, "Image"))
        self.assertEqual(load.decorators, ["@staticmethod", "@always_inline"])
        self.assertEqual(load.parameters, ["path"])
        self.assertIn("_caller_relative(path)", load.body_text)
        self.assertNotIn("_load(path: String)", load.body_text)
        self.assertEqual(twin.name, "_load")

    def test_a_header_split_over_lines_keeps_its_methods(self):
        (function,) = functions(
            "struct Matrix[rows: Int](\n    Copyable,\n):\n    def __init__(out self):\n        pass\n"
        )
        self.assertEqual(function.owner, "Matrix")

    def test_a_docstring_in_column_0_keeps_its_methods(self):
        (function,) = functions(
            'struct A:\n    """Example:\n\ndef no():\n    pass\n"""\n\n    def yes(self):\n        pass\n'
        )
        self.assertEqual((function.name, function.owner), ("yes", "A"))

    def test_a_bracket_in_a_default_string_keeps_the_functions_after_it(self):
        found = functions(
            'struct A:\n    def f(self, sep: String = "(") -> Int:\n        return 0\n\n'
            '    def g(self, path: String):\n        pass\n\n\n'
            "def h(path: String):\n    pass\n"
        )
        self.assertEqual([function.name for function in found], ["f", "g", "h"])
        self.assertEqual(found[0].parameters, ["sep"])

    def test_parameters_skip_self_and_markers(self):
        (function,) = functions(
            "def f(mut self, a: Int, b: List[Int] = [1, 2], *, c: Optional[String] = None):\n    pass\n"
        )
        self.assertEqual(function.parameters, ["a", "b", "c"])

    def test_public_files_and_functions(self):
        self.assertTrue(is_public_file("lib/src/create/image/image.mojo"))
        self.assertTrue(is_public_file("lib/src/create/image/__init__.mojo"))
        self.assertFalse(is_public_file("lib/src/create/drawing/_png.mojo"))
        self.assertFalse(is_public_file("lib/src/create/app/_platform/gpu_window.mojo"))
        load, twin = functions(LOADER)
        self.assertTrue(is_public(load))
        self.assertFalse(is_public(twin))


class LoadLibraryTest(unittest.TestCase):
    def test_a_direct_open_fails_outside_the_library_leaf(self):
        line = 'var lib = _DLHandle("libpng.so")\n'
        self.assertEqual(len(messages(load_library, ("lib/src/create/image/image.mojo", line))), 1)
        self.assertEqual(messages(load_library, ("lib/src/create/_library.mojo", line)), [])

    def test_the_type_alone_passes(self):
        self.assertEqual(
            messages(load_library, ("lib/src/create/image/image.mojo", "var lib: _DLHandle\n")), []
        )


class CanvasPointerTest(unittest.TestCase):
    def test_a_pointer_to_the_canvas_fails_outside_the_guards(self):
        line = "var canvas: Pointer[mut=True, Canvas, origin]\n"
        self.assertEqual(len(messages(canvas_pointer, ("lib/src/create/ui/ui.mojo", line))), 1)
        self.assertEqual(messages(canvas_pointer, ("lib/src/create/drawing/canvas.mojo", line)), [])


class PathFunctionsTest(unittest.TestCase):
    def test_a_loader_that_resolves_its_path_passes(self):
        self.assertEqual(messages(path_functions, ("lib/src/create/image/image.mojo", LOADER)), [])

    def test_a_loader_neither_inline_nor_resolving_fails_twice(self):
        text = LOADER.replace("    @always_inline\n", "").replace(
            "Image._load(_caller_relative(path))", "Image._load(path)"
        )
        found = messages(path_functions, ("lib/src/create/image/image.mojo", text))
        self.assertEqual(len(found), 2)
        self.assertIn("@always_inline", found[0])
        self.assertIn("_caller_relative", found[1])

    def test_internal_files_and_underscore_keywords_are_not_checked(self):
        self.assertEqual(
            messages(
                path_functions,
                ("lib/src/create/drawing/_png.mojo", "def write_png(path: String):\n    pass\n"),
                ("lib/src/create/text/font.mojo", "struct Font:\n    def __init__(out self, *, _path: String):\n        pass\n"),
            ),
            [],
        )


class LibraryCallsTwinTest(unittest.TestCase):
    def test_a_call_to_the_public_loader_fails(self):
        found = messages(
            library_calls_twin,
            ("lib/src/create/image/image.mojo", LOADER),
            ("lib/src/create/drawing/canvas.mojo", 'var image = Image.load("a.png")\n'),
        )
        self.assertEqual(len(found), 1)
        self.assertIn("Image.load", found[0])

    def test_the_twin_a_string_and_a_comment_pass(self):
        self.assertEqual(
            messages(
                library_calls_twin,
                ("lib/src/create/image/image.mojo", LOADER),
                (
                    "lib/src/create/drawing/canvas.mojo",
                    'var image = Image._load(path)\nwriter.write(\'Image.load("\')  # Image.load(\n',
                ),
            ),
            [],
        )

    def test_a_method_name_an_internal_function_shares_is_not_matched(self):
        saver = "struct Canvas:\n    @always_inline\n    def start_recording(mut self, path: String):\n        _caller_relative(path)\n"
        captures = "struct _Captures:\n    def start_recording(mut self, recording: Int):\n        pass\n"
        self.assertEqual(
            messages(
                library_calls_twin,
                ("lib/src/create/drawing/canvas.mojo", saver + "\ndef f():\n    captures.start_recording(1)\n"),
                ("lib/src/create/drawing/_captures.mojo", captures),
            ),
            [],
        )


if __name__ == "__main__":
    unittest.main()
