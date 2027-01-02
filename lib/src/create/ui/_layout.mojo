"""What every widget and layout node shares about its size: `_UNSIZED`,
the size a widget leaves for its `UI` to choose, `_sized`, `_Placement`,
how a node fits in the column or row it is in, `_shares`, how a column or
row shares out its length, `_across`, where a node sits across it, and
`_stack_size` and `_stack`, which measure and place what a column or row
stacks."""

from create.geometry import Anchor, Rectangle
from create.math import Point

from ._frame import _turned, _upright


comptime _UNSIZED = Rectangle(Point(0.0, 0.0), -1e-300, -1e-300)
"""A rectangle with no size: the default of every widget's `rect`, which a
`UI` replaces with the size the widget prefers, or the slot it is given.

Its sides are a hair below 0, which draws as 0 but which no layout gives: an
empty column is 0 by 0. So a widget whose rect equals it is one no layout has
placed, such as a new one the program put in another's place."""


def _sized(rect: Rectangle) -> Bool:
    """Whether `rect` has a size of its own, rather than being left for the
    `UI` to size."""
    return rect.width > 0 and rect.height > 0


@fieldwise_init
struct _Placement(Copyable, Movable):
    """How a node fits in the column or row it is in, as `ui.add` was told:
    the size it starts from along each axis, how much of the room left over
    it takes, and where it sits across."""

    var grow: Float64
    """Its share of the room left over: none at 0."""
    var width: Optional[Float64]
    """The width it starts from, in place of the one it prefers."""
    var height: Optional[Float64]
    """The height it starts from, in place of the one it prefers."""
    var align: Optional[Anchor]
    """Where it sits across the column or row, in place of the column's or
    row's own `align`."""
    var page: Optional[Int]
    """For a page of `Tabs`, the tab it shows under, counted from 0."""

    def __init__(out self):
        self.grow = 0
        self.width = None
        self.height = None
        self.align = None
        self.page = None


def _shares(
    bases: List[Float64], grows: List[Float64], length: Float64, gap: Float64
) -> List[Float64]:
    """The lengths of the slots a column or row `length` long gives its
    children, with `gap` between each and the next: each child's `bases`
    length, and the room left over shared among them in proportion to their
    `grows`. With no room left over, or no child that grows, each has its
    base alone."""
    var lengths = bases.copy()
    var left = length - gap * Float64(max(len(bases) - 1, 0))
    var total_grow = 0.0
    for i in range(len(bases)):
        left -= bases[i]
        total_grow += grows[i]
    if left > 0 and total_grow > 0:
        for i in range(len(lengths)):
            lengths[i] += left * grows[i] / total_grow
    return lengths^


def _across(
    slot: Rectangle,
    size: Float64,
    align: Optional[Anchor],
    sized: Bool,
    column: Bool,
) -> Rectangle:
    """Where a node goes in `slot`, the strip of a column (`column`) or the
    slot of a row it is given. Placed by `align`, it is `size` across, at
    the side `align` names: a column reads its left or right, and a row its
    top or bottom, so `TOP_LEFT` in a column is its left. With no `align`,
    it stretches across the whole slot, unless it was `sized` across by
    `ui.add`, when it is centred."""
    if not align and not sized:
        return slot
    var x = slot.position.x
    var y = slot.position.y
    if align:
        var a = align.value()
        if column:
            if (
                a == Anchor.LEFT
                or a == Anchor.TOP_LEFT
                or a == Anchor.BOTTOM_LEFT
            ):
                x = slot.left() + size / 2
            elif (
                a == Anchor.RIGHT
                or a == Anchor.TOP_RIGHT
                or a == Anchor.BOTTOM_RIGHT
            ):
                x = slot.right() - size / 2
        else:
            if a == Anchor.TOP or a == Anchor.TOP_LEFT or a == Anchor.TOP_RIGHT:
                y = slot.top() - size / 2
            elif (
                a == Anchor.BOTTOM
                or a == Anchor.BOTTOM_LEFT
                or a == Anchor.BOTTOM_RIGHT
            ):
                y = slot.bottom() + size / 2
    if column:
        return Rectangle(Point(x, y), size, slot.height)
    return Rectangle(Point(x, y), slot.width, size)


def _stack_size(
    sizes: List[Tuple[Float64, Float64]], gap: Float64, column: Bool
) -> Tuple[Float64, Float64]:
    """The size of a stack of children `sizes` big, with `gap` between each
    and the next: one under the other for a `column`, as wide as the widest
    and as tall as them all; side by side otherwise, the other way round."""
    var width = 0.0
    var height = 0.0
    for i in range(len(sizes)):
        ref size = sizes[i]
        var between = gap if i > 0 else 0.0
        if column:
            width = max(width, size[0])
            height += size[1] + between
        else:
            width += size[0] + between
            height = max(height, size[1])
    return (width, height)


def _stack(
    rect: Rectangle,
    sizes: List[Tuple[Float64, Float64]],
    placements: List[_Placement],
    align: Optional[Anchor],
    gap: Float64,
    column: Bool,
) -> List[Rectangle]:
    """Where each of the children `sizes` big goes in a stack filling
    `rect`: one under the other from the top for a `column`, side by side
    from the left otherwise, with `gap` between each and the next. Along
    the stack each starts from its size and shares the room left over by
    its `placements`' grow (`_shares`); across it, each sits as `_across`
    says, by its own `align`, or the stack's `align` when it has none. A
    turned `rect` is filled as if upright, and each place turned with it."""
    var upright = _upright(rect)
    # along the stack: what each starts from, and its grow
    var bases = List[Float64]()
    var grows = List[Float64]()
    for i in range(len(sizes)):
        bases.append(sizes[i][1] if column else sizes[i][0])
        grows.append(placements[i].grow)
    var lengths = _shares(
        bases, grows, upright.height if column else upright.width, gap
    )
    var places = List[Rectangle]()
    # from the top of a column, or the left of a row
    var at = upright.top() if column else upright.left()
    for i in range(len(lengths)):
        var length = lengths[i]
        var slot: Rectangle
        if column:
            slot = Rectangle(
                Point(upright.position.x, at - length / 2),
                upright.width,
                length,
            )
            at -= length + gap
        else:
            slot = Rectangle(
                Point(at + length / 2, upright.position.y),
                length,
                upright.height,
            )
            at += length + gap
        # across: stretched, or set by its own or the stack's `align`
        ref placement = placements[i]
        places.append(
            _turned(
                rect,
                _across(
                    slot,
                    sizes[i][0] if column else sizes[i][1],
                    placement.align if placement.align else align,
                    Bool(placement.width) if column else Bool(placement.height),
                    column,
                ),
            )
        )
    return places^
