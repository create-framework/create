"""The title of a run that is given none."""

from .program import Program


def _title_of[P: Program]() -> String:
    """The name of `P`'s struct in words: the title of a run given none."""
    return _words_of(reflect[P].base_name())


def _words_of(name: StringSpan) -> String:
    """`name` with a space before each word but the first, where a capital
    letter or a number starts a word: `SpaceGame` is "Space Game", `HTTPServer`
    is "HTTP Server", `Asteroids3D` is "Asteroids 3D", and `Level2Boss` is
    "Level 2 Boss"."""
    var bytes = name.as_bytes()
    var words = String()
    var start = 0
    for i in range(1, len(bytes)):
        var before = bytes[i - 1]
        var byte = bytes[i]
        var after = bytes[i + 1] if i + 1 < len(bytes) else UInt8(0)
        var starts_word = (
            _is_upper(byte)
            and (
                _is_lower(before)
                or (
                    (_is_upper(before) or _is_digit(before))
                    and _is_lower(after)
                )
            )
        ) or (_is_digit(byte) and (_is_lower(before) or _is_upper(before)))
        if starts_word:
            words += name[byte=start:i]
            words += " "
            start = i
    words += name[byte = start : len(bytes)]
    return words^


def _is_upper(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("A")) and byte <= UInt8(ord("Z"))


def _is_lower(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("a")) and byte <= UInt8(ord("z"))


def _is_digit(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("0")) and byte <= UInt8(ord("9"))
