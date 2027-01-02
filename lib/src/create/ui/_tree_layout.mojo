"""Internal: how a `UI` lays out its tree, in two passes: every node's size,
from what is inside it outwards, then its place, from the top level
inwards. The sums each column, row, panel, and scroll area does are in
`_layout.mojo`."""

from create.geometry import Align, Rectangle
from create.math import Point
from create.drawing import Canvas
from ._frame import _from_local, _to_local, _turned, _upright
from ._layout import _Placement, _UNSIZED, _stack, _stack_size
from ._node import (
    _COLUMN,
    _Node,
    _PANEL,
    _ROW,
    _SCROLL_AREA,
    _SPACE,
    _TABS,
    _describe_widget,
    _measure_widget,
    _place_widget,
)
from ._theme import _Theme
from ._widgets import _Widgets
from .orientation import Orientation


def _lay_out_tree(
    mut nodes: List[_Node],
    mut widgets: _Widgets,
    roots: List[Int],
    order: List[Int],
    mut canvas: Canvas,
    theme: _Theme,
) raises:
    """Take in the rects the program set since the last layout, size
    every widget, from what is inside it outwards, then place them, from
    the top level inwards."""
    _take_moves(nodes, widgets)
    # Two kinds of node are measured by how they were last placed: a scroll
    # area's width has room for its bar, but whether it has one depends on
    # its height, and a label that wraps is as tall as its width makes it.
    # So the tree is laid out again until placing changes neither: twice
    # when one of them changed, and once more when a taller label gives a
    # scroll area its bar, which narrows the label.
    var before = _measured_by(nodes, widgets)
    for _ in range(_MOST_PASSES):
        _size_and_place(nodes, widgets, roots, order, canvas, theme)
        var after = _measured_by(nodes, widgets)
        if after == before:
            break
        before = after^


comptime _MOST_PASSES = 5
"""The most times one layout sizes and places the tree: more than any tree
should need, so that one which never settles can't hang the program."""


def _measured_by(nodes: List[_Node], widgets: _Widgets) -> List[Float64]:
    """What the next measuring reads of how the tree was last placed: which
    scroll areas have a bar, their stack being taller than they are, and the
    width of each label that wraps."""
    var measured_by = List[Float64]()
    for index in range(len(nodes)):
        if nodes[index].removed:
            continue
        var node = _describe_widget(widgets[index])
        if node.overflows:
            measured_by.append(Float64(index))
        if node.wraps:
            measured_by.append(Float64(index))
            measured_by.append(node.rect.width)
    return measured_by^


def _size_and_place(
    mut nodes: List[_Node],
    mut widgets: _Widgets,
    roots: List[Int],
    order: List[Int],
    mut canvas: Canvas,
    theme: _Theme,
) raises:
    """Lay the tree out once: size every widget, then place them all."""
    for index in range(len(nodes)):
        nodes[index].placed = False
    var sizes = List[Tuple[Float64, Float64]](
        length=len(nodes), fill=(0.0, 0.0)
    )
    # backwards through the drawing order: every node after what is in it
    var i = len(order) - 1
    while i >= 0:
        _measure_from(nodes, widgets, order[i], canvas, theme, sizes)
        i -= 1
    for root in roots.copy():
        _place_from(
            nodes,
            widgets,
            root,
            nodes[root].local.copy(),
            List[Rectangle](),
            canvas,
            theme,
            sizes,
        )


def _take_moves(mut nodes: List[_Node], widgets: _Widgets):
    """Place by hand each widget whose rect the program set since the
    last layout, where it set it: its `local` measured back from the
    frame it was last placed in. A widget at the top level that the
    tree sizes keeps its rect as its own, so is left as it is. One the
    program replaced with a new widget, given no rect, is placed as the old
    one was."""
    for index in range(len(nodes)):
        if nodes[index].removed or not nodes[index].laid:
            continue
        var rect = _describe_widget(widgets[index]).rect
        if rect == nodes[index].laid.value() or rect == _UNSIZED:
            continue
        nodes[index].laid = rect
        if not nodes[index].parent and nodes[index].sized_by_ui:
            continue
        var frame = nodes[index].frame.copy()
        nodes[index].local = _to_local(frame.value(), rect) if frame else rect
        nodes[index].sized_by_ui = False


def _measure_from(
    mut nodes: List[_Node],
    mut widgets: _Widgets,
    index: Int,
    mut canvas: Canvas,
    theme: _Theme,
    mut sizes: List[Tuple[Float64, Float64]],
) raises:
    """Work out the size the node at `index` prefers, into `sizes`, from
    the sizes of what is in it, already there."""
    var node = _describe_widget(widgets[index])
    var width: Float64
    var height: Float64
    if node.kind == _COLUMN or node.kind == _ROW:
        # a widget with a size of its own keeps its place, and takes no
        # room in the column or row
        var placed = List[Tuple[Float64, Float64]]()
        for child in _placed_children(nodes, index):
            placed.append(sizes[child])
        var size = _stack_size(
            placed, node.gap.or_else(theme.spacing), node.kind == _COLUMN
        )
        width = size[0]
        height = size[1]
    elif node.kind == _SPACE:
        width = node.amount.or_else(2 * theme.spacing)
        height = width
    elif node.kind == _SCROLL_AREA:
        if not nodes[index].sized_by_ui:
            width = node.rect.width
            height = node.rect.height
        else:
            # as big as what it stacks, with room round it for a focus
            # ring, up to its `max_height`, and for the bar it was last
            # placed with
            var margin = 2 * theme.ring_reach()
            var placed = List[Tuple[Float64, Float64]]()
            for child in _placed_children(nodes, index):
                placed.append(sizes[child])
            var size = _stack_size(
                placed, node.gap.or_else(theme.spacing), True
            )
            width = size[0] + margin
            height = size[1] + margin
            if node.max_height:
                height = min(height, node.max_height.value())
            if node.overflows:
                width += theme.scroll_bar_width()
    elif node.kind == _PANEL:
        if not nodes[index].sized_by_ui:
            width = node.rect.width
            height = node.rect.height
        else:
            # fitted round what it places, stacked as in a column or a row
            var placed = List[Tuple[Float64, Float64]]()
            for child in _placed_children(nodes, index):
                placed.append(sizes[child])
            var size = _stack_size(
                placed,
                node.gap.or_else(theme.spacing),
                node.orientation == Orientation.VERTICAL,
            )
            width = size[0]
            height = size[1]
            var padding = node.padding.or_else(2 * theme.spacing)
            width += 2 * padding
            height += 2 * padding
    elif node.kind == _TABS:
        # the strip, and its selected page stacked beneath it
        var stacked: List[Tuple[Float64, Float64]] = [
            _measure_widget(widgets[index], canvas, theme)
        ]
        for child in _placed_children(nodes, index):
            stacked.append(sizes[child])
        var size = _stack_size(stacked, theme.spacing, True)
        width = size[0]
        height = size[1]
    else:
        width, height = _measure_widget(widgets[index], canvas, theme)
    # the size `ui.add` was given wins over the one it prefers
    ref placement = nodes[index].placement
    sizes[index] = (
        placement.width.or_else(width),
        placement.height.or_else(height),
    )


def _place_from(
    mut nodes: List[_Node],
    mut widgets: _Widgets,
    index: Int,
    slot: Optional[Rectangle],
    clips: List[Rectangle],
    mut canvas: Canvas,
    theme: _Theme,
    sizes: List[Tuple[Float64, Float64]],
) raises:
    """Place the node at `index`: in `slot` when what it is in gives it
    one, at the size it prefers when it was added with none, and where
    it is otherwise; then what is inside it. `clips` are the windows of
    the scroll areas it is in, which it shows only inside. A hidden node
    is left where it is."""
    if not nodes[index].shown():
        return
    nodes[index].placed = True
    nodes[index].clips = clips.copy()
    var node = _describe_widget(widgets[index])
    var rect = node.rect
    var has_pages = node.kind == _TABS and Bool(nodes[index].children)
    var strip_height = 0.0
    if has_pages:
        strip_height = _measure_widget(widgets[index], canvas, theme)[1]
    if slot:
        rect = slot.value()
    elif nodes[index].sized_by_ui:
        # at the size it prefers, where it is and turned as it is; the rect
        # of tabs is their strip, which stays there whatever page is beneath
        if rect == _UNSIZED and nodes[index].laid:
            rect = nodes[index].laid.value()  # a new widget in its place
        rect = Rectangle(
            rect.position,
            sizes[index][0],
            strip_height if has_pages else sizes[index][1],
            rotation=rect.rotation,
        )
    # tabs with pages: the strip, and the room beneath it for the selected
    # page
    var pages = Optional[Rectangle](None)
    if has_pages:
        var split = _split_tabs(
            nodes,
            index,
            rect,
            Bool(slot),
            strip_height,
            theme.spacing,
            sizes,
        )
        rect = split[0]
        pages = split[1]
    var children = nodes[index].children.copy()
    # how far what a scroll area stacks runs, the room for a focus ring
    # above and below it included, to keep its offset within
    var content = 0.0
    if node.kind == _SCROLL_AREA:
        var placed = List[Tuple[Float64, Float64]]()
        for child in _placed_children(nodes, index):
            placed.append(sizes[child])
        content = (
            _stack_size(placed, node.gap.or_else(theme.spacing), True)[1]
            + 2 * theme.ring_reach()
        )
    if slot or nodes[index].sized_by_ui or node.kind == _SCROLL_AREA:
        _place_widget(widgets[index], rect, content, theme)
    # what the layout left it with, to tell a rect the program sets
    nodes[index].laid = _describe_widget(widgets[index]).rect
    if node.kind == _COLUMN or node.kind == _ROW:
        _place_stack(
            nodes,
            widgets,
            index,
            rect,
            rect,
            node.align,
            node.gap.or_else(theme.spacing),
            node.kind == _COLUMN,
            clips,
            canvas,
            theme,
            sizes,
        )
    elif node.kind == _PANEL:
        # inset as if upright, then turned with the panel
        var inside = _turned(
            rect,
            _upright(rect).inset(node.padding.or_else(2 * theme.spacing)),
        )
        _place_stack(
            nodes,
            widgets,
            index,
            inside,
            rect,
            node.align,
            node.gap.or_else(theme.spacing),
            node.orientation == Orientation.VERTICAL,
            clips,
            canvas,
            theme,
            sizes,
        )
    elif node.kind == _SCROLL_AREA:
        # its widgets, stacked as tall as they are, moved up by the
        # offset; what is inside sees no more than the window
        var described = _describe_widget(widgets[index])
        var offset = described.offset
        # the stack leaves room for the bar while it is taller, and for
        # a focus ring all round
        var bar = theme.scroll_bar_width() if described.overflows else 0.0
        var reach = theme.ring_reach()
        var windows = clips.copy()
        windows.append(rect)
        # placed as if upright, then turned with the scroll area
        var upright = _upright(rect)
        var stacked = _turned(
            rect,
            Rectangle(
                Point(
                    upright.position.x - bar / 2,
                    upright.top() + offset - content / 2,
                ),
                upright.width - bar - 2 * reach,
                content - 2 * reach,
            ),
        )
        # what is placed by hand, measured from the window's centre as
        # it is at the top, so it scrolls with the stack
        var scrolled = _turned(
            rect,
            Rectangle(
                Point(upright.position.x, upright.position.y + offset),
                upright.width,
                upright.height,
            ),
        )
        _place_stack(
            nodes,
            widgets,
            index,
            stacked,
            scrolled,
            node.align,
            node.gap.or_else(theme.spacing),
            True,
            windows,
            canvas,
            theme,
            sizes,
        )
    elif pages:
        _place_stack(
            nodes,
            widgets,
            index,
            pages.value(),
            pages.value(),
            None,
            theme.spacing,
            True,
            clips,
            canvas,
            theme,
            sizes,
        )
    else:
        for child in children:
            _place_from(
                nodes, widgets, child, None, clips, canvas, theme, sizes
            )


def _split_tabs(
    nodes: List[_Node],
    index: Int,
    rect: Rectangle,
    whole: Bool,
    strip_height: Float64,
    gap: Float64,
    sizes: List[Tuple[Float64, Float64]],
) -> Tuple[Rectangle, Rectangle]:
    """Where the tabs at `index`, which have pages, put their strip and
    their selected page: the strip at the top, `strip_height` tall, and the
    page `gap` beneath it, as if upright, then turned with `rect`. When
    `whole`, `rect` is the room for both, given by what they are in;
    otherwise it is the strip, placed by hand or at the top level, and the
    page runs beneath it as tall as it prefers."""
    var upright = _upright(rect)
    var strip = upright.height
    var page: Float64
    if whole:
        strip = min(strip_height, upright.height)
        page = max(upright.height - strip - gap, 0.0)
    else:
        var placed = List[Tuple[Float64, Float64]]()
        for child in _placed_children(nodes, index):
            placed.append(sizes[child])
        page = _stack_size(placed, gap, True)[1]
    var top = upright.top()
    var x = upright.position.x
    return (
        _turned(
            rect, Rectangle(Point(x, top - strip / 2), upright.width, strip)
        ),
        _turned(
            rect,
            Rectangle(
                Point(x, top - strip - gap - page / 2), upright.width, page
            ),
        ),
    )


def _place_stack(
    mut nodes: List[_Node],
    mut widgets: _Widgets,
    index: Int,
    rect: Rectangle,
    frame: Rectangle,
    align: Optional[Align],
    gap: Float64,
    column: Bool,
    clips: List[Rectangle],
    mut canvas: Canvas,
    theme: _Theme,
    sizes: List[Tuple[Float64, Float64]],
) raises:
    """Place what is inside the node at `index` as a stack filling
    `rect` (`_stack`): those it places one under the other for a
    `column`, side by side otherwise, `gap` apart and across by `align`;
    those placed by hand at their `local` rect, measured from `frame`'s
    centre and turned with it."""
    var placed = _placed_children(nodes, index)
    var placed_sizes = List[Tuple[Float64, Float64]]()
    var placements = List[_Placement]()
    for child in placed:
        var size = sizes[child]
        ref placement = nodes[child].placement
        if (
            column
            and not placement.width
            and _describe_widget(widgets[child]).wraps
        ):
            # set at a side rather than stretched, it still wraps to fit
            size[0] = min(size[0], rect.width)
        placed_sizes.append(size)
        placements.append(placement.copy())
    var places = _stack(rect, placed_sizes, placements, align, gap, column)
    var next = 0
    for child in nodes[index].children.copy():
        var given: Optional[Rectangle] = None
        if next < len(placed) and placed[next] == child:
            given = places[next]
            next += 1
        elif nodes[child].local:
            given = _from_local(frame, nodes[child].local.value())
        if nodes[child].shown():
            # a rect the program sets is measured back from it
            nodes[child].frame = frame
        _place_from(nodes, widgets, child, given, clips, canvas, theme, sizes)


def _placed_children(nodes: List[_Node], index: Int) -> List[Int]:
    """The children a column, row, panel, scroll area, or tabs at `index`
    places: those shown and added with no size of their own. The rest
    keep their place."""
    var placed = List[Int]()
    for child in nodes[index].children:
        ref node = nodes[child]
        if node.sized_by_ui and node.shown():
            placed.append(child)
    return placed^
