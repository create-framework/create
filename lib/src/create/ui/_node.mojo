"""Internal: the nodes a `UI` keeps, and the only code that knows which
kinds of widget a node holds."""

from std.reflection import SourceLocation, reflect
from std.utils import Variant

from create._native import at, hand_over, layout_of, take
from create._stop import _stop
from create.app import App, Cursor
from create.geometry import Align, Circle, Rectangle
from create.math import OptionalNumber, Point, Vector
from create.drawing import Canvas
from .clickable import Clickable
from .button import Button
from .checkbox import Checkbox
from .label import Label
from .picture import Picture
from ._navigation import _Focus
from ._frame import _Framed, _from_frame, _turned
from ._layout import _Placement, _UNSIZED
from ._tree_widget import _Changing, _TreeWidget
from .column import Column
from .row import Row
from .space import Space
from .scroll_area import ScrollArea
from .orientation import Orientation
from .panel import Panel
from .progress_bar import ProgressBar
from .slider import Slider
from .switch import Switch
from .choice_group import ChoiceGroup
from .tabs import Tabs
from .number_field import NumberField
from .dropdown import Dropdown
from .text_field import TextField
from ._theme import _Theme
from ._kind import _Kind
from ._standalone import _Looked


comptime _Widget = Variant[
    Button,
    Checkbox,
    Switch,
    ChoiceGroup,
    Tabs,
    Label,
    Panel,
    Slider,
    TextField,
    NumberField,
    Dropdown,
    Picture,
    ProgressBar,
    Column,
    Row,
    Space,
    ScrollArea,
]
"""The kinds of node a tree holds. Storage only: what each does is its own,
reached through `_describe_kind`, `_draw_widget`, `_update_widget`,
`_measure_widget`, and `_place_widget`."""


def _kind_of[W: AnyType]() -> Int:
    """`W`'s place among the kinds `_Widget` holds, or -1 if it holds no
    `W`: how a widget's kind crosses into the compiled library, so that the
    program never builds a `_Widget`, whose moves and destructor reach
    every kind.

    Each kind carries its number (`_Kind`); `_check_kinds` holds the
    numbers to `_Widget`'s order."""
    comptime if conforms_to(W, _Kind):
        return W._KIND
    return -1


def _holds_widgets[W: AnyType]() -> Bool:
    """Whether a widget can be added inside a `W`."""
    comptime kind = _kind_of[W]()
    return (
        kind == Panel._KIND
        or kind == Column._KIND
        or kind == Row._KIND
        or kind == ScrollArea._KIND
        or kind == Tabs._KIND
    )


def _check_kinds():
    """Fail the library's build when a widget's `_KIND` isn't its place
    among the kinds `_Widget` holds."""
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        comptime assert conforms_to(T, _Kind), "every kind carries a _KIND"
        comptime assert T._KIND == i, "a widget's _KIND is out of order"


def _widget_layout(kind: Int, seed: Int) -> Int:
    """`layout_of` the widget of kind `kind` (see `_kind_of`), carried on
    from `seed`: what the library compares with the number the program
    passes for the widget it hands over."""
    comptime for i in range(len(_Widget.Ts)):
        if kind == i:
            return layout_of[_Widget.Ts[i]](seed)
    return 0


def _take_widget(kind: Int, address: Int) -> _Widget:
    """The widget of kind `kind` (see `_kind_of`) that `hand_over` put at
    `address`, moved out of its cell into a `_Widget`: the library's half of
    a widget crossing the boundary."""
    _check_kinds()
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        comptime assert conforms_to(T, Movable)
        comptime assert conforms_to(T, Deinitable)
        if kind == i:
            return _Widget(take[T](address))
    debug_assert(False, "no kind of widget has the number ", kind)
    return _Widget(Space())


def _update_alone(
    kind: Int,
    widget: Int,
    mut app: App,
    mut canvas: Canvas,
    location: SourceLocation,
) raises:
    """Update the widget of kind `kind` at `widget`, used on its own, in
    the canvas's colours and font: the library's half of a widget's public
    `update`. One without a rect stops the program: only a `UI` gives a
    widget one, so on its own it would be drawn as nothing."""
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        if kind == i:
            var theme = _Theme.default(
                canvas.color_scheme(), canvas._style.font
            )
            comptime if conforms_to(T, _TreeWidget):
                if _rect_of(at[T](widget)) == _UNSIZED:
                    _stop_without_a_rect[T](location)
                at[T](widget)._update(
                    app, canvas, theme, free=True, at=location
                )
            elif i == Panel._KIND:
                if at[Panel](widget).rect == _UNSIZED:
                    _stop_without_a_rect[Panel](location)
                at[Panel](widget)._update(app, canvas, theme)
            return


def _rect_of[W: AnyType](widget: W) -> Rectangle:
    """The rect of a widget that can be used on its own."""
    comptime if conforms_to(W, _Framed):
        return widget._frame()
    elif conforms_to(W, _Kind):
        comptime if W._KIND == Dropdown._KIND:
            return rebind[Dropdown](widget).rect
        elif W._KIND == NumberField._KIND:
            return rebind[NumberField](widget).rect
    return Rectangle(Point(0.0, 0.0), 0.0, 0.0)


def _stop_without_a_rect[W: AnyType](at: SourceLocation):
    """Stop the program for a `W` updated on its own without a rect."""
    _stop(
        reflect[W].base_name(),
        (
            "needs a rect to be used on its own: only a UI gives one to a"
            " widget added without it"
        ),
        at,
    )


def _draw_alone(kind: Int, widget: Int, mut canvas: Canvas):
    """Draw the widget of kind `kind` at `widget`, used on its own: the
    library's half of a widget's `draw`."""
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        if kind == i:
            comptime if conforms_to(T, _Framed):
                at[T](widget)._draw_framed(canvas)
            elif i == Dropdown._KIND:
                at[Dropdown](widget)._draw_field(canvas)
                at[Dropdown](widget)._draw_list(canvas)
            elif i == NumberField._KIND:
                at[NumberField](widget)._draw_here(canvas)
            return


def _settle_look_of(kind: Int, widget: Int):
    """Work out the look of the widget of kind `kind` at `widget`: the
    library's half of the end of a widget's constructor."""
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        if kind == i:
            comptime if conforms_to(T, _Looked):
                at[T](widget)._settle_look()
            return


def _blank_look_of(kind: Int) -> Int:
    """The blank look of the widget of kind `kind`, handed over by address:
    the library's half of the start of a widget's constructor. 0 for a kind
    without a look."""
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        if kind == i:
            comptime if conforms_to(T, _Looked):
                return hand_over(T._blank_look())
            return 0
    return 0


@fieldwise_init
struct _Node(Movable):
    """Where a widget is in the tree, and how the tree treats it. The widget
    itself is kept apart, in the `UI`'s `_Widgets`: laying out a `_Node`
    then needs no widget's layout, so the program, which reads nodes, never
    lays out every kind of widget, which cost every program that uses a
    `UI` about two and a half seconds of its build."""

    var parent: Optional[Int]
    var children: List[Int]
    var sized_by_ui: Bool
    """Added with no size of its own: the tree gives it the size it prefers
    every frame, unless what it is in places it."""
    var enabled: Bool
    """Whether the tree lets it and what is inside it react: `ui.set_enabled`
    sets it, apart from each widget's own `enabled`."""
    var visible: Bool
    """Whether it and what is inside it are shown: `ui.set_visible` sets it.
    See `shown`."""
    var generation: Int
    """How many nodes had been at its place in the list before it."""
    var removed: Bool
    """Whether `ui.remove` has removed it, leaving its place free for the
    next node added."""
    var placement: _Placement
    """How it fits in the column or row it is in: what `ui.add` was told."""
    var clips: List[Rectangle]
    """What of it can be seen and clicked: the windows of the `ScrollArea`s it
    is in, outermost first, as the last layout left them, each turned as its
    area is. It shows only inside all of them, and all of it when there are
    none."""
    var tooltip: Optional[String]
    """The text shown near it while the pointer rests on it, or while it
    has focus from the keyboard or a gamepad: `ui.set_tooltip` sets it."""
    var local: Optional[Rectangle]
    """Where a widget placed by hand goes, measured from what it is in:
    from its centre, in its upright frame, or from the origin at the top
    level. Every layout places it there, wherever what it is in is and
    however it is turned."""
    var laid: Optional[Rectangle]
    """The rect the last layout left the widget with, or the one it was
    added with before the first: a widget whose rect differs from it at
    the next layout was moved by the program."""
    var frame: Optional[Rectangle]
    """What the last layout measured its `local` from: what it is in, or,
    in a scroll area, its window moved by the offset. `None` at the top
    level and before the first layout, where a rect is its own `local`."""
    var widget: Int
    """Where its widget is, as its own type rather than the `_Widget` around
    it, set by the library as it keeps the widget: what `ui[handle]` reads,
    without a call into the library. The widget sits on the heap, so the
    address holds until the node is removed. 0 for a removed node."""
    var unselected: Bool
    """Whether it is a page of `Tabs` whose tab isn't selected, as of the
    last layout: hidden, with what is inside it, whatever `visible` says."""
    var placed: Bool
    """Whether the last layout placed it: not when it was hidden then, or has
    been added since. It isn't drawn until a layout has."""

    def shown(self) -> Bool:
        """Whether it and what is inside it are shown, apart from what it
        is inside: `visible`, and, for a page of `Tabs`, its tab selected."""
        return self.visible and not self.unselected


comptime _WIDGET = 0
comptime _PANEL = 1
comptime _COLUMN = 2
comptime _ROW = 3
comptime _SPACE = 4
comptime _SCROLL_AREA = 5
comptime _TABS = 6


@fieldwise_init
struct _Description(Copyable, Movable):
    """What layout and hit-testing need to know about a node."""

    var kind: Int
    var rect: Rectangle
    """Where it is now; a `Space` has none, and no size."""
    var takes_pointer: Bool
    """Whether it is hit where it is, rather than letting the pointer
    through."""
    var gap: OptionalNumber
    var align: Optional[Align]
    """Where a column or row sets its children across it: stretched when
    `None`."""
    var amount: OptionalNumber
    """A space's size, when set."""
    var orientation: Orientation
    """Which way a panel lays out its children."""
    var padding: OptionalNumber
    """A panel's padding, when set."""
    var offset: Float64
    """How far down its stack a scroll area shows."""
    var max_height: OptionalNumber
    """The tallest a scroll area grows, when set."""
    var overflows: Bool
    """Whether what a scroll area stacks is taller than it, so it scrolls."""
    var room: Float64
    """How far a scroll area can scroll."""
    var focusable: Bool
    """Whether it can take focus: a widget that reacts, while enabled."""
    var takes_typing: Bool
    var arrow_axis: Vector
    """The arrow that steps it: that one and the opposite one change it, as
    left and right step a slider, rather than move focus away.
    `Vector.ZERO` when none does."""
    var push_axis: Vector
    """As `arrow_axis`, for a gamepad's push."""
    var ring: Optional[Rectangle]
    """The shape its focus ring goes round, when it is a rectangle."""
    var ring_circle: Optional[Circle]
    """The shape its focus ring goes round, when it is a circle."""
    var held: Bool
    """Whether the mouse holds it: pressed on it and not let go."""
    var captures_keys: Bool
    """Whether it takes every key and push itself while focused, such as a
    dropdown with its list open: the arrows, Enter, Space, Escape, and the
    gamepad's buttons, which then move and clear no focus."""
    var popup: Optional[Rectangle]
    """What it draws over everything else, such as a dropdown's open list,
    while it does."""
    var focus_request: Optional[Bool]
    """Whether the program asked the widget itself for focus (`True`) or
    for it to let go (`False`) since its last update."""
    var hit_shapes: List[Rectangle]
    """The shapes the pointer hits it in, when not its whole `rect`: a
    rounded button's rounded rect, or each part of a number field."""
    var cursor: Optional[Cursor]
    """The cursor it asks for this frame: the hand or the I-beam while it is
    hovered or held, and nothing otherwise."""
    var selected: Int
    """The selected tab of `Tabs`, whose pages show: -1 for other kinds."""
    var wraps: Bool
    """Whether it is as tall as its width makes it, as a label that wraps
    is."""

    def __init__(out self, kind: Int, rect: Rectangle, takes_pointer: Bool):
        self.kind = kind
        self.rect = rect
        self.takes_pointer = takes_pointer
        self.gap = None
        self.align = None
        self.amount = None
        self.orientation = Orientation.VERTICAL
        self.padding = None
        self.offset = 0
        self.max_height = None
        self.overflows = False
        self.room = 0
        self.focusable = False
        self.takes_typing = False
        self.arrow_axis = Vector.ZERO
        self.push_axis = Vector.ZERO
        self.ring = None
        self.ring_circle = None
        self.held = False
        self.captures_keys = False
        self.popup = None
        self.focus_request = None
        self.hit_shapes = []
        self.cursor = None
        self.selected = -1
        self.wraps = False

    def hit(self, point: Point) -> Bool:
        """Whether `point` hits it: inside one of its `hit_shapes`, or its
        `rect` when it has none."""
        if not self.hit_shapes:
            return self.rect.contains(point)
        for shape in self.hit_shapes:
            if shape.contains(point):
                return True
        return False


@fieldwise_init
struct _Reply(Copyable, Movable):
    """What `_update_widget` gives back: the look of what sits on the node,
    whether it was a scroll area that moved, and whether the widget was
    clicked or changed, which the program may act on."""

    var theme: _Theme
    var scrolled: Bool
    var acted: Bool


# The only functions that know which kinds of node a tree holds: each
# matches a node's kind and hands it to that kind's own fields and methods.
# A widget that is a `_TreeWidget` is updated, measured, and placed through
# one branch shared by every such kind, and drawn through one shared by
# every `_Framed` widget, so a new widget needs an arm in `_Widget`, the
# conformance, and a branch in `_describe_kind`, which differs for each.
# The layout nodes, and the widgets that are updated, placed, or drawn their
# own way, keep branches of their own.


def _describe_widget(widget: _Widget) -> _Description:
    """What layout and hit-testing need to know about a node that holds
    `widget`. A widget gives its ring and the shapes the pointer hits it in
    upright, in the frame where its rect is; they are turned with its rect
    here, onto the canvas, so no widget turns them itself."""
    var described = _describe_kind(widget)
    var rect = described.rect.copy()
    if described.ring:
        described.ring = _turned(rect, described.ring.value())
    if described.ring_circle:
        var circle = described.ring_circle.value()
        described.ring_circle = Circle(
            _from_frame(rect, circle.position), circle.radius
        )
    for ref shape in described.hit_shapes:
        shape = _turned(rect, shape)
    return described^


def _describe_kind(widget: _Widget) -> _Description:
    """`_describe_widget` for each kind of widget, its shapes upright."""
    if widget.isa[Button]():
        ref button = widget[Button]
        var described = _Description(_WIDGET, button.rect, True)
        described.cursor = _hand_over(button)
        described.focusable = button.enabled
        described.ring = button._ring()
        described.hit_shapes = [button._hit_shape()]
        described.held = button.is_pressed()
        return described^
    if widget.isa[Checkbox]():
        ref checkbox = widget[Checkbox]
        var described = _Description(_WIDGET, checkbox.rect, True)
        described.cursor = _hand_over(checkbox)
        described.focusable = checkbox.enabled
        described.ring = checkbox._ring()
        described.held = checkbox.is_pressed()
        return described^
    if widget.isa[Switch]():
        ref switch = widget[Switch]
        var described = _Description(_WIDGET, switch.rect, True)
        described.cursor = _hand_over(switch)
        described.focusable = switch.enabled
        described.ring = switch._ring()
        described.held = switch.is_pressed()
        return described^
    if widget.isa[ChoiceGroup]():
        ref group = widget[ChoiceGroup]
        var described = _Description(_WIDGET, group.rect, True)
        described.cursor = _hand_over(group)
        described.focusable = group.enabled
        described.arrow_axis = group._axis()
        described.push_axis = group._push_axis()
        described.ring_circle = group._ring()
        described.hit_shapes = [group._control()]
        described.held = group.is_pressed()
        return described^
    if widget.isa[Tabs]():
        ref tabs = widget[Tabs]
        var described = _Description(_TABS, tabs.rect, True)
        described.selected = tabs.selected
        described.cursor = _hand_over(tabs)
        described.focusable = tabs.enabled
        described.hit_shapes = tabs._hit_shapes()
        described.arrow_axis = tabs._axis()
        described.push_axis = tabs._axis()
        described.ring = tabs._ring()
        described.held = tabs.is_pressed()
        return described^
    if widget.isa[Slider]():
        ref slider = widget[Slider]
        var described = _Description(_WIDGET, slider.rect, True)
        described.cursor = _hand_over(slider)
        described.focusable = slider.enabled
        described.arrow_axis = slider._axis()
        described.push_axis = slider._axis()
        described.ring = slider._ring()
        described.hit_shapes = [slider._control()]
        described.held = slider.is_pressed()
        return described^
    if widget.isa[TextField]():
        ref field = widget[TextField]
        var described = _Description(_WIDGET, field.rect, True)
        described.cursor = _text_over(field)
        described.focusable = field.enabled
        described.takes_typing = True
        described.hit_shapes = [field._hit_shape()]
        described.held = field.is_pressed()
        described.focus_request = field._focus_request
        return described^
    if widget.isa[NumberField]():
        ref number = widget[NumberField]
        var described = _Description(_WIDGET, number.rect, True)
        described.cursor = number._cursor()
        described.focusable = number.enabled
        described.takes_typing = True
        described.hit_shapes = number._hit_shapes()
        # it takes every arrow, as a text field does; a gamepad's up and
        # down move focus on past it
        described.push_axis = Vector.RIGHT
        described.held = number.is_pressed()
        described.focus_request = number._field._focus_request
        return described^
    if widget.isa[Dropdown]():
        ref dropdown = widget[Dropdown]
        var described = _Description(_WIDGET, dropdown.rect, True)
        described.cursor = _hand_over(dropdown)
        described.focusable = dropdown.enabled
        described.ring = dropdown._ring()
        described.hit_shapes = [dropdown._ring()]
        # an open list holds the mouse, so another tree leaves it alone
        described.held = dropdown.is_pressed() or dropdown.is_open()
        described.popup = dropdown._popup()
        described.captures_keys = dropdown.is_open()
        return described^
    if widget.isa[Panel]():
        # covers what is beneath it
        ref panel = widget[Panel]
        var described = _Description(_PANEL, panel.rect, True)
        described.orientation = panel.orientation
        described.padding = panel.padding
        described.gap = panel.gap
        described.align = panel.align
        return described^
    if widget.isa[ProgressBar]():
        # the pointer passes through it, as through text
        return _Description(_WIDGET, widget[ProgressBar].rect, False)
    if widget.isa[Label]():
        # the pointer passes through text
        ref label = widget[Label]
        var described = _Description(_WIDGET, label.rect, False)
        described.wraps = label.wrap
        return described^
    if widget.isa[Picture]():
        # the pointer passes through it, as through text
        return _Description(_WIDGET, widget[Picture].rect, False)
    if widget.isa[Column]():
        ref column = widget[Column]
        var described = _Description(_COLUMN, column.rect, False)
        described.gap = column.gap
        described.align = column.align
        return described^
    if widget.isa[Row]():
        ref row = widget[Row]
        var described = _Description(_ROW, row.rect, False)
        described.gap = row.gap
        described.align = row.align
        return described^
    if widget.isa[ScrollArea]():
        ref area = widget[ScrollArea]
        # covers what is beneath it, so the wheel scrolls it anywhere
        var described = _Description(_SCROLL_AREA, area.rect, True)
        if area._pointer.hovered or area._pointer.held:
            described.cursor = Cursor.HAND  # its thumb, to drag
        described.offset = area.offset
        described.gap = area.gap
        described.align = area.align
        described.max_height = area.max_height
        described.overflows = area._overflows()
        described.room = area._room()
        described.held = area._pointer.held
        return described^
    # no size of its own: the column or row it is in sizes it
    var described = _Description(
        _SPACE, Rectangle(Point(0.0, 0.0), 0.0, 0.0), False
    )
    described.amount = widget[Space].amount
    return described^


def _draw_popup(widget: _Widget, mut canvas: Canvas):
    """Draw what `widget` draws over everything else."""
    if widget.isa[Dropdown]():
        widget[Dropdown]._draw_list(canvas)


def _draw_widget(widget: _Widget, mut canvas: Canvas):
    """Draw `widget`: a scroll area its bar; a column, row, or space nothing."""
    if widget.isa[Dropdown]():
        widget[Dropdown]._draw_field(canvas)  # its list comes later
    elif widget.isa[ScrollArea]():
        widget[ScrollArea]._draw_bar(canvas)
    else:
        comptime for i in range(len(_Widget.Ts)):
            comptime T = _Widget.Ts[i]
            comptime if conforms_to(T, _Framed):
                if widget.isa[T]():
                    widget[T]._draw_framed(canvas)
                    return
        if widget.isa[NumberField]():
            widget[NumberField]._draw_here(canvas)


def _update_widget(
    mut widget: _Widget,
    mut app: App,
    mut canvas: Canvas,
    theme: _Theme,
    *,
    free: Bool,
    focus: _Focus,
    disabled: Bool,
    wheel: Bool,
    at: SourceLocation,
) raises -> _Reply:
    """Update `widget` in `theme`; `free` when it is the topmost under the
    pointer, and `wheel` when it is the scroll area the wheel scrolls.
    Gives back the look of what sits on it, whether it was a scroll area
    that moved, and whether it was clicked or changed."""
    var reply = _Reply(theme.copy(), False, False)
    if widget.isa[Panel]():
        ref panel = widget[Panel]
        panel._update(app, canvas, theme)
        reply.theme.surface = panel.surface_color()
        reply.theme.content = panel.content_color()
    elif widget.isa[ScrollArea]():
        ref area = widget[ScrollArea]
        area._update(
            app,
            canvas,
            theme,
            free=free,
            wheel=wheel,
            disabled=disabled,
        )
        reply.scrolled = area._scrolled
    else:
        comptime for i in range(len(_Widget.Ts)):
            comptime T = _Widget.Ts[i]
            comptime if conforms_to(T, _TreeWidget):
                if widget.isa[T]():
                    widget[T]._update(
                        app,
                        canvas,
                        theme,
                        free=free,
                        focus=focus,
                        disabled=disabled,
                        at=at,
                    )
                    comptime if conforms_to(T, Clickable):
                        reply.acted = widget[T].just_clicked()
                    comptime if conforms_to(T, _Changing):
                        if widget[T].just_changed():
                            reply.acted = True
                    return reply^
    return reply^


def _measure_widget(
    widget: _Widget, mut canvas: Canvas, theme: _Theme
) raises -> Tuple[Float64, Float64]:
    """The size `widget` prefers in `theme`."""
    comptime for i in range(len(_Widget.Ts)):
        comptime T = _Widget.Ts[i]
        comptime if conforms_to(T, _TreeWidget):
            if widget.isa[T]():
                return widget[T]._measure(canvas, theme)
    return (0.0, 0.0)


def _place_widget(
    mut widget: _Widget, rect: Rectangle, content: Float64, theme: _Theme
):
    """Place `widget` in `rect`: for a scroll area, onto a stack `content`
    tall."""
    if widget.isa[Panel]():
        widget[Panel].rect = rect
    elif widget.isa[Column]():
        widget[Column].rect = rect
    elif widget.isa[Row]():
        widget[Row].rect = rect
    elif widget.isa[ScrollArea]():
        widget[ScrollArea]._place(rect, content, theme.scroll_bar_width())
    else:
        comptime for i in range(len(_Widget.Ts)):
            comptime T = _Widget.Ts[i]
            comptime if conforms_to(T, _TreeWidget):
                if widget.isa[T]():
                    widget[T]._place(rect)
                    return


def _hand_over[W: Clickable](widget: W) -> Optional[Cursor]:
    """The hand while `widget` is hovered or held, as something to click or
    drag; nothing otherwise."""
    if widget.is_hovered() or widget.is_pressed():
        return Cursor.HAND
    return None


def _text_over(field: TextField) -> Optional[Cursor]:
    """The I-beam while `field` is hovered or held, as somewhere to type;
    nothing otherwise."""
    if field.is_hovered() or field.is_pressed():
        return Cursor.TEXT
    return None
