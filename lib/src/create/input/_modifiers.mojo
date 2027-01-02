"""Internal: the modifier keys held, as an event records them and a key binding
needs them."""

from std.bit import pop_count

from .key import Key


struct _Modifiers(Copyable, Equatable, ImplicitlyCopyable, Movable):
    """Which of Ctrl, Shift, Alt, and Super are held, or needed: either side
    of each."""

    var _bits: Int

    def __init__(
        out self,
        *,
        ctrl: Bool = False,
        shift: Bool = False,
        alt: Bool = False,
        super: Bool = False,
    ):
        self._bits = (
            Int(ctrl) | Int(shift) << 1 | Int(alt) << 2 | Int(super) << 3
        )

    def __eq__(self, other: _Modifiers) -> Bool:
        return self._bits == other._bits

    def ctrl(self) -> Bool:
        return self._bits & 1 != 0

    def shift(self) -> Bool:
        return self._bits & 2 != 0

    def alt(self) -> Bool:
        return self._bits & 4 != 0

    def super(self) -> Bool:
        return self._bits & 8 != 0

    def count(self) -> Int:
        return pop_count(self._bits)

    @staticmethod
    def of(key: Key) -> _Modifiers:
        """The modifier `key` itself is, either side of it; none for any
        other key."""
        return _Modifiers(
            ctrl=Key.CTRL._matches(key),
            shift=Key.SHIFT._matches(key),
            alt=Key.ALT._matches(key),
            super=Key.SUPER._matches(key),
        )

    def without(self, other: _Modifiers) -> _Modifiers:
        """These but for `other`'s."""
        var rest = self
        rest._bits &= ~other._bits
        return rest

    def include(self, needed: _Modifiers) -> Bool:
        """Whether every one of `needed` is among these."""
        return self._bits & needed._bits == needed._bits
