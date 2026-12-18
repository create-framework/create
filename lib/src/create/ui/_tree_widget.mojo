"""Internal: `_TreeWidget`, what a `UI` asks of every widget it keeps, and
`_Changing`, what it asks of a widget whose value changes."""

from std.reflection import SourceLocation
from create.app import App
from create.geometry import Rectangle
from create.drawing import Canvas
from ._navigation import _Focus
from ._theme import _Theme


trait _TreeWidget(Movable):
    """A widget a `UI` updates, measures, and places through one branch for
    every kind, rather than a branch of its own. Each method has the same
    signature in every widget, so the tree calls them all alike: a widget
    ignores what it has no use for."""

    def _update(
        mut self,
        mut app: App,
        mut canvas: Canvas,
        theme: _Theme,
        *,
        free: Bool,
        focus: _Focus = _Focus.standalone(),
        disabled: Bool = False,
        at: SourceLocation,
    ) raises:
        """`update` in `theme`, as a `UI` updates it. `free` is false when
        another widget is over it at the pointer, `focus` is what the
        `UI`'s focus means for it, `disabled` disables it as part of a
        disabled part of the `UI`, whatever its own `enabled`, and `at` is
        the program's line a mistake in it names."""
        ...

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The width and height it prefers in `theme`."""
        ...

    def _place(mut self, rect: Rectangle):
        """Move it to `rect`, where the layout puts it."""
        ...


trait _Changing:
    """A widget with a value a person changes, such as a checkbox's tick or
    a slider's value. After updating one, a `UI` asks whether it changed,
    to give the program a frame to show what it does in response."""

    def just_changed(self) -> Bool:
        """Whether its last `update` changed its value."""
        ...
