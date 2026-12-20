from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
)
from create.drawing._svg_css import _parse_stylesheet


def test_rules_and_declarations() raises -> None:
    var rules = _parse_stylesheet(
        ".st0{fill:#E05D5D;}\n.st1 { stroke : red ; stroke-width:2 }"
    )
    assert_equal(len(rules), 2)
    assert_equal(rules[0].selectors[0].classes[0], "st0")
    assert_equal(rules[0].declarations[0].name, "fill")
    assert_equal(rules[0].declarations[0].value, "#E05D5D")
    assert_equal(len(rules[1].declarations), 2)
    assert_equal(rules[1].declarations[1].name, "stroke-width")


def test_selectors() raises -> None:
    var rules = _parse_stylesheet("path.a.b, #logo, rect, * {fill: red}")
    ref s = rules[0].selectors
    assert_equal(len(s), 4)
    assert_equal(s[0].element, "path")
    assert_equal(len(s[0].classes), 2)
    assert_equal(s[1].id, "logo")
    assert_equal(s[2].element, "rect")
    assert_equal(s[3].element, "*")
    assert_true(s[0].matches("path", "", ["b", "a", "c"]))
    assert_false(s[0].matches("path", "", ["a"]))
    assert_false(s[0].matches("rect", "", ["a", "b"]))
    assert_true(s[3].matches("circle", "", []))
    assert_true(s[1].specificity() > s[0].specificity())
    assert_true(s[0].specificity() > s[2].specificity())


def test_unsupported_selectors_are_left_out() raises -> None:
    var rules = _parse_stylesheet(
        "g path, g>path, [fill], a:hover {fill: red} g path, .ok {fill: blue}"
    )
    assert_equal(len(rules), 1)
    assert_equal(len(rules[0].selectors), 1)
    assert_equal(rules[0].selectors[0].classes[0], "ok")


def test_comments_and_at_rules_are_left_out() raises -> None:
    var rules = _parse_stylesheet(
        "/* a { fill: red } */ @import url(x.css);"
        " @media print { .a { fill: red } } @font-face { font-family: x }"
        " .b { fill: /* the brand's */ blue }"
    )
    assert_equal(len(rules), 1)
    assert_equal(rules[0].selectors[0].classes[0], "b")
    assert_equal(rules[0].declarations[0].value, "blue")


def test_important() raises -> None:
    var rules = _parse_stylesheet(".a { fill: red !important; stroke: blue }")
    assert_true(rules[0].declarations[0].important)
    assert_equal(rules[0].declarations[0].value, "red")
    assert_false(rules[0].declarations[1].important)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
