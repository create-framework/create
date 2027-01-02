"""`UI`, the widget tree: widgets kept together, updated and drawn in one
call each, in a shared look, with only the topmost under the pointer
reacting to it.
"""

from std.atomic import Atomic
from std.ffi import _Global
from std.math import clamp, isnan
from std.memory import ArcPointer, OwnedPointer
from std.os import abort
from std.reflection import SourceLocation, call_location

from create.app import App, Cursor
from create.geometry import Align, Circle, Rectangle
from create.input import Action, Key, Mouse
from create.math import Number, OptionalNumber, Point, Vector
from create.drawing import Canvas, Drawable, Style, Text
from create.text import Font
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    check,
    entry,
    hand_over,
    layout_of,
)
from create._stop import _stop
from ._frame import (
    _frame_transform,
    _in_frame,
    _sticks_out,
    _turned,
    _upright,
    _visible,
)
from .widget_handle import WidgetHandle
from create.color.color_scheme import ColorScheme
from .focus_ring import FocusRing
from .state_layers import StateLayers
from ._navigation import (
    _after_arrow,
    _Focus,
    _PadRepeat,
    _arrow_push,
    _keys,
    _nearest,
    _pad,
    _pad_push,
)
from ._layout import _Placement, _UNSIZED, _sized
from ._widgets import _Widgets
from ._tree_layout import _lay_out_tree
from ._node import (
    _Description,
    _Node,
    _SCROLL_AREA,
    _SPACE,
    _Widget,
    _describe_widget,
    _draw_popup,
    _holds_widgets,
    _kind_of,
    _take_widget,
    _draw_widget,
    _update_widget,
)
from .space import Space
from .scroll_area import ScrollArea
from .tabs import Tabs
from ._text_size import _measure, _measure_height
from ._theme import (
    _CONTROL_HEIGHT,
    _CORNER_RADIUS,
    _LOOKS_LAYOUT,
    _SPACING,
    _Styles,
    _Theme,
    _TooltipLook,
)


comptime _UpdateUI = def(Int, Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_ui_update`: the `UI`'s, the `App`'s, and the `Canvas`'s
addresses, a `Slot[SourceLocation]`'s with the program's line, the program's
`_UI_LAYOUT`, and an error `String`'s address; `False`, with the error
written, if the update raised or the layouts differ."""

comptime _DrawUI = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_ui_draw`: the `UI`'s and the `Canvas`'s addresses and the
program's `_UI_LAYOUT`; `False`, having drawn nothing, if the layouts
differ."""


comptime _AddNode = def(Int, Int, Int, Int, Int, Int) thin abi("C") -> Int
"""`create_ui_add_node`: the `UI`'s address, the widget's kind (`_kind_of`),
the address of the cell `hand_over` moved the widget into, the parent's
index or -1 at the top level, the `_Placement`'s address, and the program's
`layout_of[W](_UI_LAYOUT)` for the widget's type `W`; the new node's index,
or -1, having taken nothing, if the layouts differ."""

comptime _RemoveNode = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_ui_remove`: the `UI`'s address, the index of the node to remove,
and the program's `_UI_LAYOUT`; `False`, having removed nothing, if the
layouts differ."""

comptime _UI_LAYOUT = layout_of[UI, _Node, Style, _Tooltip](_LOOKS_LAYOUT)
"""The sizes of `UI` and of what it keeps behind pointers, its nodes,
styles, and looks (`_LOOKS_LAYOUT`), as one number. The program passes its own to the library, which
refuses a `UI` whose number differs from its own: the sign of a library
built from other source. A widget's layout is checked where it crosses, by
`layout_of[W](_UI_LAYOUT)`: listing every kind's here would make every
program lay out every kind, which costs seconds to compile."""

comptime _TOOLTIP_DELAY = 0.5
"""How long, in seconds, the pointer rests on a widget before its tooltip
shows."""

comptime _TOOLTIP_PADDING = 8.0
"""The room either side of a tooltip's text, inside its box, and half of it
above and below."""

comptime _TOOLTIP_GAP = 6.0
"""The gap between a widget and its tooltip."""


comptime _NOT_A_NODE = (
    "ui.add takes a Button, Checkbox, Switch, ChoiceGroup, Tabs, Label,"
    " Panel, Slider, TextField, NumberField, Dropdown, Picture, ProgressBar,"
    " Column, Row, Space or ScrollArea"
)
comptime _NOT_A_CONTAINER = (
    "ui.add adds a widget inside a Panel, Column, Row, ScrollArea or Tabs only"
)


@fieldwise_init
struct _Tooltip(Copyable, Movable):
    """A tooltip as this frame shows it: its text, where its box is, and
    the look it is drawn in."""

    var text: String
    var rect: Rectangle
    var look: ArcPointer[_TooltipLook]
    """Behind a pointer, as a widget's look is: see `_Looked`."""


struct UI(Drawable, Movable):
    """Widgets kept together: added once, then updated and drawn each frame
    in one call each.

    ```mojo
    # In `__init__`, building the `ui` field and keeping a handle:
    var ui = UI()
    var card = ui.add(Panel())  # fitted round what is in it
    _ = ui.add(Label("Ready?"), card)
    var play = ui.add(Button("Play"), card)

    # In `update`:
    self.ui.update(app, canvas)
    with canvas.overlay():  # on the screen; leave it out to draw in the world
        canvas.draw(self.ui)
    if self.ui[self.play].just_clicked():
        self.start()
    ```

    A widget added inside another is drawn after it, so on top of it, and
    takes the look of what it sits on: text on a panel takes the panel's
    content colour.

    A widget added with no `rect` of its own is sized by the tree every
    frame, to the size it prefers, unless what it is in places it: a
    `Column` stacks what is inside it, a `Row` sets it side by side, a
    `Panel` stacks it down its inside as a column does, or sets it side by
    side as a row does with `orientation=Orientation.HORIZONTAL`, and a
    `ScrollArea` stacks it as a column does and shows the part that fits. A
    panel with no size fits round what is inside it. Where widgets overlap, only the
    topmost under the pointer reacts to it, and a `Panel` covers what is
    beneath it.

    `ui.hide(handle)` hides a widget and everything inside it until
    it is shown again, and `ui.remove(handle)` takes them out of the tree for
    good.

    `update` hit-tests through `canvas.to_local`, so call it in the same
    transform and camera the tree is drawn in.
    """

    var _nodes: List[_Node]
    var _widgets: _Widgets
    """Each node's widget, by the node's index: kept apart from the nodes,
    by the library, so that the program never names a `_Widget`."""
    var _roots: List[Int]
    var _free: List[Int]
    """The places in `_nodes` that removed nodes left, for the next nodes
    added."""
    var _reveal: Optional[Int]
    """A node to scroll into view at the next `update`: one focus moved to
    from the keyboard, a gamepad, or code, or one `scroll_to` named."""
    var _identity: Int
    """A number no other `UI` ever has, even once this one is dropped, which
    tells its handles from another's; 0 until its first widget is added."""
    var _color_scheme: Optional[ColorScheme]
    """The colour scheme set with `set_color_scheme`, if any."""
    var _canvas_color_scheme: ColorScheme
    """The canvas's colour scheme at the last `update`, which it draws in
    unless `_color_scheme` is set."""
    var _font: Optional[Font]
    """The font set with `set_font`, if any."""
    var _canvas_font: Optional[Font]
    """The canvas's font at the last `update`, which it draws its text in
    unless `_font` is set."""
    var _styles: ArcPointer[_Styles]
    """What `set_style` sets, on the heap: seventeen `Style`s inline made a `UI`
    12 KB, and moving one through a pointer, as `run` moves a program,
    took the compiler gigabytes."""
    var _corner_radius: Float64
    var _spacing: Float64
    var _control_height: Float64
    var _state_layers: StateLayers
    var _focus_ring: FocusRing
    var _cursors: Bool
    var _tooltips: Bool
    var _player: Optional[Int]
    var _focused: Optional[Int]
    """The node with focus."""
    var _focus_visible: Bool
    """Whether focus came from the keyboard, a gamepad, or code, so its ring
    shows; a click gives focus without one."""
    var _focus_from_gamepad: Bool
    var _pad_repeat: _PadRepeat
    var _arrow_moved: Bool
    """Whether an arrow key moved focus this frame, so it doesn't also
    step the slider it lands on."""
    var _events_from: Int
    """While `_arrow_moved`, the first of the frame's keyboard events after
    that key's own: see `_after_arrow`."""
    var _accepted_by_keys: Bool
    """Whether `Action.UI_ACCEPT`'s keys went down this frame, read once
    for every node's focus."""
    var _accepted_by_pad: Bool
    """Whether `Action.UI_ACCEPT`'s buttons went down this frame on a pad
    that drives the tree."""
    var _direction_typed: Bool
    """Whether a key of `UI_UP`, `UI_DOWN`, `UI_LEFT`, or `UI_RIGHT` was
    typed this frame."""
    var _back: Bool
    """Whether Escape or the east button backed out of the focused widget
    this frame, rather than taking its focus away."""
    var _pad_move: Vector
    """This frame's push on a gamepad, which a focused slider may take."""
    var _claimant: Int
    """Its number for claiming the keyboard and mouse, from
    `App._new_claimant()`; 0 until its first `update`."""
    var _frame: Int
    """The frame it was last updated in."""
    var _drawing_request: Optional[ArcPointer[Int]]
    """The run's `Time._drawing_request`, through which `draw` asks for a
    frame; `None` until its first `update`."""
    var _tip_node: Optional[Int]
    """The node the pointer last rested on that has a tooltip."""
    var _tip_since: Float64
    """When the pointer came to rest on it, by the real clock."""
    var _tip_dismissed: Bool
    """Whether a press hid its tooltip until the pointer leaves it."""
    var _tip: Optional[_Tooltip]
    """The tooltip to draw this frame, if any."""
    var _pointed_at: Bool
    """Whether the pointer was over one of its widgets at its last
    `update`."""
    var _key_used: Bool
    """Whether a key acted on it at its last `update`: moved or took away
    focus, or pressed, stepped, or typed into the focused widget."""

    def __init__(out self, *, player: Optional[Int] = None):
        """A tree whose focus any gamepad moves, unless `player` names one,
        as each player's menu in a split-screen game would."""
        self._player = player
        self._focused = None
        self._focus_visible = False
        self._focus_from_gamepad = False
        self._pad_repeat = _PadRepeat()
        self._arrow_moved = False
        self._events_from = 0
        self._accepted_by_keys = False
        self._accepted_by_pad = False
        self._direction_typed = False
        self._pad_move = Vector.ZERO
        self._back = False
        self._claimant = 0
        self._frame = -1
        self._drawing_request = None
        self._pointed_at = False
        self._key_used = False
        self._nodes = []
        self._widgets = _Widgets()
        self._roots = []
        self._free = []
        self._identity = 0
        self._tip_node = None
        self._tip_since = 0
        self._tip_dismissed = False
        self._tip = None
        self._reveal = None
        self._color_scheme = None
        self._canvas_color_scheme = ColorScheme.light()
        self._font = None
        self._canvas_font = None
        self._styles = ArcPointer(_Styles())
        self._corner_radius = _CORNER_RADIUS
        self._spacing = _SPACING
        self._control_height = _CONTROL_HEIGHT
        self._state_layers = StateLayers()
        self._focus_ring = FocusRing()
        self._cursors = True
        self._tooltips = True

    # ----------------------------------------------------------- building

    def add[W: Copyable](mut self, var widget: W) -> WidgetHandle[W]:
        """Add `widget` at the top level, drawn above everything added
        before it. It is a `Button`, `Checkbox`, `Switch`, `ChoiceGroup`,
        `Tabs`, `Label`, `Panel`, `Slider`, `NumberField`, `Dropdown`,
        `TextField`, `Picture`, `ProgressBar`, `Column`, `Row`, `Space`, or
        `ScrollArea`;
        anything else doesn't compile."""
        comptime assert _kind_of[W]() >= 0, _NOT_A_NODE
        return self._new_node(widget^, None, _Placement())

    @always_inline
    def add[
        W: Copyable, P: Copyable
    ](
        mut self,
        var widget: W,
        parent: WidgetHandle[P],
        *,
        grow: OptionalNumber = None,
        width: OptionalNumber = None,
        height: OptionalNumber = None,
        align: Optional[Align] = None,
        page: Optional[Int] = None,
    ) -> WidgetHandle[W]:
        """Add `widget` inside `parent`: drawn after it and after what was
        added inside it before, and in the look of what it sits on. Only a
        `Panel`, `Column`, `Row`, `ScrollArea`, or `Tabs` can be a parent;
        anything else doesn't compile.

        A widget added with a `rect` of its own is placed by hand, and its
        `rect` is measured from `parent`: its position is how far it is from
        `parent`'s centre, as if `parent` were upright, so it moves, turns,
        and scrolls with `parent`. Each layout then sets the widget's `rect`
        to where it is on the canvas, so `ui[handle].rect` reads where it
        is. Move it with `place`, measured from `parent`, or by setting its
        `rect`, on the canvas.

        ```mojo
        # In `__init__`: a close button in the sign's top-right corner,
        # wherever the sign is or turns.
        var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
        var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
        ```

        In a column or row, `width` and `height` set the size it starts
        from, in place of the one it prefers, so two buttons given the same
        `width` are as wide as each other:

        ```mojo
        # In `__init__`: two buttons of one width, side by side.
        var buttons = ui.add(Row(), column)
        var ok = ui.add(Button("OK"), buttons, width=120)
        var cancel = ui.add(Button("Cancel"), buttons, width=120)
        ```

        The room a column or row has left over, once each widget has the
        size it starts from, goes to the widgets added with a `grow`, in
        proportion to it. A `width` of 0 with a `grow` gives exact shares:
        `grow=1` and `grow=3` take a quarter and three quarters. `align`
        sets where it sits across the column or row, in place of the
        column's or row's own `align`, and a widget given a `width` in a
        column, or a `height` in a row, is centred across it unless aligned.
        A negative or NaN `grow`, `width`, or `height` stops the program,
        and so does any of the four given with a widget that has a `rect` of
        its own, which the column or row doesn't place.

        Added to `Tabs`, `widget` is the page of the tab `page` counts from
        0 at the left, shown beneath the tabs while that tab is selected and
        hidden while another is, so the tabs switch their pages themselves.
        Pages stack as in a column, and the tabs and their selected page
        take room in what the tabs are in as one:

        ```mojo
        # In `__init__`: two pages, one under each tab.
        var tabs = ui.add(Tabs(["General", "Audio"]), panel)
        var general = ui.add(Column(), tabs, page=0)
        var audio = ui.add(Column(), tabs, page=1)
        ```

        A widget added to `Tabs` without a `page`, a `page` given for any
        other parent, or a negative `page` stops the program.
        """
        comptime assert _kind_of[W]() >= 0, _NOT_A_NODE
        comptime assert _holds_widgets[P](), _NOT_A_CONTAINER
        comptime in_tabs = _kind_of[P]() == Tabs._KIND
        if in_tabs and not page:
            _stop(
                "UI.add",
                "a widget added to Tabs needs page=, the tab it shows under",
                call_location(),
            )
        if not in_tabs and page:
            _stop(
                "UI.add",
                "page= is for a widget added to Tabs only",
                call_location(),
            )
        if page and page.value() < 0:
            _stop(
                "UI.add",
                String("page must be 0 or more, got ", page.value()),
                call_location(),
            )
        if not (  # NaN included
            grow.or_else(0) >= 0
            and width.or_else(0) >= 0
            and height.or_else(0) >= 0
        ):
            _stop(
                "UI.add",
                String(
                    "grow, width and height must be 0 or more, got grow=",
                    grow.or_else(0),
                    ", width=",
                    width.or_else(0),
                    ", height=",
                    height.or_else(0),
                ),
                call_location(),
            )
        var inside = self._index_of(parent, "UI.add", call_location())
        var placement = _Placement(
            grow.or_else(0), width._value, height._value, align, page
        )
        var handle = self._new_node(widget^, inside, placement^)
        if (grow or width or height or align) and not self._nodes[
            handle._index
        ].sized_by_ui:
            _stop(
                "UI.add",
                (
                    "grow, width, height, and align are for a widget the UI"
                    " places, and this one has a rect of its own"
                ),
                call_location(),
            )
        return handle

    @always_inline
    def _new_node[
        W: Copyable
    ](
        mut self,
        var widget: W,
        parent: Optional[Int],
        var placement: _Placement,
    ) -> WidgetHandle[W]:
        """Keep `widget` in a node of its own, inside `parent` or at the top
        level, and hand back its handle.

        The library builds the node (`_new_node_here`): building it reads
        the widget's rect through `_describe`, which reaches every kind of
        widget, and wrapping the widget in a `_Widget` would compile every
        kind's moves. So the widget crosses as itself, with its kind's
        number, and only the library builds the `_Widget`."""
        var index: Int
        var widget_address = hand_over(widget^)
        try:
            index = entry[_AddNode, "create_ui_add_node"]()(
                address(self),
                _kind_of[W](),
                widget_address,
                parent.or_else(-1),
                address(placement),
                layout_of[W](_UI_LAYOUT),
            )
        except e:
            # `ui.add` can't raise: a library that can't be found ends
            # the program, as drawing a `UI` through one does.
            abort(String(e))
        _ = placement^  # passed by address only: kept alive past the call
        if index < 0:
            abort(DIFFERENT_VERSION)
        return WidgetHandle[W](
            index, self._nodes[index].generation, self._identity
        )

    def _new_node_here(
        mut self,
        kind: Int,
        widget: Int,
        parent: Optional[Int],
        var placement: _Placement,
    ) -> Int:
        """`_new_node`, in the library: the node for the widget of `kind`'s
        number handed over at `widget`, in a place a removed node left when
        there is one, added to `parent`'s children or to the top level.
        Gives back its index.

        It takes the widget by address, as the entry point does, rather than
        as a `_Widget`: naming a `_Widget` in a `UI` method's signature
        makes every program that names a `UI` lay out every kind of widget.
        """
        if self._identity == 0:
            self._identity = _next_ui_id()
        var index: Int
        if self._free:
            index = self._free.pop()
            var generation = self._nodes[index].generation + 1
            self._nodes[index] = _Node(
                parent,
                [],
                False,
                True,
                True,
                generation,
                False,
                placement^,
                [],
                None,
                None,
                None,
                None,
                0,
                False,
                False,
            )
        else:
            index = len(self._nodes)
            self._nodes.append(
                _Node(
                    parent,
                    [],
                    False,
                    True,
                    True,
                    0,
                    False,
                    placement^,
                    [],
                    None,
                    None,
                    None,
                    None,
                    0,
                    False,
                    False,
                )
            )
        self._widgets.put(index, _take_widget(kind, widget))
        self._nodes[index].widget = self._widgets.address_of(index)
        var rect = self._describe(index).rect
        self._nodes[index].sized_by_ui = not _sized(rect)
        if not self._nodes[index].sized_by_ui:
            # placed by hand: its rect is measured from what it is in, or
            # from the origin at the top level
            self._nodes[index].local = rect
        self._nodes[index].laid = rect
        if parent:
            self._nodes[parent.value()].children.append(index)
        else:
            self._roots.append(index)
        return index

    def _index_of[
        W: Copyable
    ](
        self, handle: WidgetHandle[W], subject: StaticString, at: SourceLocation
    ) -> Int:
        """Where the node `handle` names is, stopping the program when the
        handle is another `UI`'s or its widget has been removed. `subject`
        and `at` name the public call and the program's line that made it,
        for the stop's message."""
        if handle._tree != self._identity:
            _stop(subject, "the WidgetHandle belongs to another UI", at)
        ref node = self._nodes[handle._index]
        if node.removed or node.generation != handle._generation:
            _stop(
                subject,
                "the WidgetHandle's widget was removed from the UI",
                at,
            )
        return handle._index

    @always_inline
    def __getitem__[
        W: Copyable
    ](ref self, handle: WidgetHandle[W]) -> ref[self] W:
        """The widget `handle` names, to read or change:
        `ui[play].text = "Go"`, or `if ui[play].just_clicked():`.

        It is the widget itself, inside the `UI`, so while one is in use no
        other can be: `Vector(ui[x].value, ui[y].value)` doesn't compile in a
        method that changes the `UI`. Read each into a variable first, or
        read with `get`, which hands back a copy.

        Its `rect` is where it is on the canvas, as the last layout left it,
        or, before the tree's first `update`, the one it was added with.
        Setting it moves the widget there at the next `update`. A widget
        inside a column, row, panel, or scroll area is then placed by hand,
        as `place` would place it: it moves, turns, and scrolls with what it
        is in from there, and takes no room in it.

        ```mojo
        # In `update`: the badge follows the mouse, wherever its panel is.
        self.ui[self.badge].rect.position = app.input.mouse_position
        ```"""
        var index = self._index_of(handle, "UI.__getitem__", call_location())
        return Pointer[W, origin_of(self)](
            unsafe_from_address=self._widget_address[W](index)
        )[]

    @always_inline
    def get[W: Copyable](self, handle: WidgetHandle[W]) -> W:
        """A copy of the widget `handle` names, to read: as many can be read
        in one expression as you like, as in
        `Vector(ui.get(x).value, ui.get(y).value)`. Changing the copy
        changes nothing in the `UI`; change a widget through `ui[handle]`.
        """
        var index = self._index_of(handle, "UI.get", call_location())
        return Pointer[W, origin_of(self)](
            unsafe_from_address=self._widget_address[W](index)
        )[].copy()

    @always_inline
    def _widget_address[W: Copyable](self, index: Int) -> Int:
        """Where the widget of the node at `index`, a `W`, is: kept in its
        node by the library, which keeps the widgets, so that the program
        never names a `_Widget`. `ui.add` checked `W`'s layout as the
        widget crossed, and the handle's checks hold it to that widget."""
        return self._nodes[index].widget

    @always_inline
    def remove[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Take the widget `handle` names out of the tree, and everything
        inside it, for good: they are no longer laid out, updated, or drawn,
        and the focus leaves them. Their handles name nothing afterwards, so
        drop them; to take a widget away for a while, hide it with
        `set_visible` instead.

        ```mojo
        # In `update`, with `ui: UI` and `items: List[WidgetHandle[Button]]`
        # fields: the item clicked is used up.
        for i in range(len(self.items)):
            if self.ui[self.items[i]].just_clicked():
                self.ui.remove(self.items.pop(i))
                break
        ```
        """
        var index = self._index_of(handle, "UI.remove", call_location())
        # Removing drops the widget, whose `_Widget` destructor reaches
        # every kind, so the library does it.
        var removed: Bool
        try:
            removed = entry[_RemoveNode, "create_ui_remove"]()(
                address(self), index, _UI_LAYOUT
            )
        except e:
            abort(String(e))  # unreachable: `ui.add` found the library
        if not removed:
            abort(DIFFERENT_VERSION)

    def _remove(mut self, index: Int):
        """`remove`, given the node's index."""
        self._check_tree()
        var parent = self._nodes[index].parent
        if parent:
            _drop(self._nodes[parent.value()].children, index)
        else:
            _drop(self._roots, index)
        var pending: List[Int] = [index]
        while pending:
            var at = pending.pop()
            if self._focused and self._focused.value() == at:
                self.clear_focus()
            if self._reveal and self._reveal.value() == at:
                self._reveal = None  # not for the widget that takes its place
            if self._tip_node and self._tip_node.value() == at:
                self._tip_node = None  # nor the time the pointer rested
            ref node = self._nodes[at]
            pending.extend(node.children.copy())
            node.children = []
            self._widgets.put(at, _Widget(Space()))  # lets go of what it held
            node.widget = 0
            node.parent = None
            node.removed = True
            self._free.append(at)
        self._check_tree()

    def _check_tree(self):
        """Fail a `debug_assert` when the tree's links disagree, naming the
        first link that does: see `_tree_fault`. Walks every node, so only a
        build with assertions on pays for it."""

        def holds() {imm self} -> Bool:
            return not self._tree_fault()

        debug_assert(
            holds,
            "the UI tree's links disagree: ",
            _TreeFault(Pointer(to=self)),
        )

    def _tree_fault(self) -> Optional[String]:
        """The first link in the tree that disagrees with the others, in
        words, or `None` when they all agree: each node in use is reached
        exactly once by walking down from the roots, each child names the
        node that lists it as its parent, a root has no parent, and a removed
        node is listed once among the free places, with no parent and no
        children."""
        var count = len(self._nodes)
        var free = List[Int](length=count, fill=0)
        for index in self._free:
            free[index] += 1
        for index in range(count):
            ref node = self._nodes[index]
            if node.removed:
                if node.parent or node.children:
                    return String(
                        "removed node ", index, " is still linked to the tree"
                    )
                if free[index] != 1:
                    return String(
                        "removed node ",
                        index,
                        " is listed ",
                        free[index],
                        " times among the free places, not once",
                    )
                continue
            if free[index] != 0:
                return String(
                    "node ",
                    index,
                    " is in use but listed among the free places",
                )
            for child in node.children:
                ref parent = self._nodes[child].parent
                if not parent or parent.value() != index:
                    return String(
                        "node ",
                        index,
                        " lists node ",
                        child,
                        " among its children, but node ",
                        child,
                        " doesn't name it as its parent",
                    )
        for root in self._roots:
            ref parent = self._nodes[root].parent
            if parent:
                return String(
                    "node ",
                    root,
                    " is listed among the roots, but names node ",
                    parent.value(),
                    " as its parent",
                )
        # A removed node has no children and no parent, so walking down can
        # reach one only as a root.
        var reached = List[Bool](length=count, fill=False)
        var pending = self._roots.copy()
        while pending:
            var at = pending.pop()
            if reached[at]:
                return String("node ", at, " is reached twice from the roots")
            reached[at] = True
            if self._nodes[at].removed:
                return String("removed node ", at, " is listed among the roots")
            pending.extend(self._nodes[at].children.copy())
        for index in range(count):
            if not self._nodes[index].removed and not reached[index]:
                return String(
                    "node ",
                    index,
                    " is in use but can't be reached from the roots",
                )
        return None

    @always_inline
    def is_visible[W: Copyable](self, handle: WidgetHandle[W]) -> Bool:
        """Whether the widget `handle` names is shown: neither it nor
        anything it is inside is hidden. A page of `Tabs`, with what is
        inside it, is shown while its tab is selected, as of the tree's last
        `update`."""
        return not self._hidden(
            self._index_of(handle, "UI.is_visible", call_location())
        )

    @always_inline
    def set_visible[
        W: Copyable
    ](mut self, handle: WidgetHandle[W], visible: Bool):
        """Show the widget `handle` names, and everything inside it, or hide
        them: a hidden part of the tree isn't drawn, takes no room in a
        column or row, reacts to nothing, takes no focus, and lets go of
        focus it has. Its widgets keep their fields, so showing it again
        brings it back as it was, from the tree's next `update`, which
        makes room for it.

        `set_visible` takes a condition; for a fixed choice, `show` and
        `hide` read better. A page of `Tabs` shows only while its tab is
        selected as well.

        ```mojo
        # In `update`: the advanced settings show while their box is ticked.
        var ticked = self.ui[self.advanced].checked
        self.ui.set_visible(self.advanced_settings, ticked)
        ```
        """
        self._nodes[
            self._index_of(handle, "UI.set_visible", call_location())
        ].visible = visible

    @always_inline
    def show[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Show the widget `handle` names, and everything inside it, again,
        as it was when it was hidden, from the tree's next `update`. Widgets
        are shown unless hidden; see `set_visible`."""
        self._nodes[
            self._index_of(handle, "UI.show", call_location())
        ].visible = True

    @always_inline
    def hide[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Hide the widget `handle` names, and everything inside it: it
        isn't drawn, takes no room, reacts to nothing, and lets go of focus,
        but keeps its fields for `show` to bring back. See `set_visible`.

        ```mojo
        # In `update`: the menu closes once a choice is made.
        if self.ui[self.start].just_clicked():
            self.ui.hide(self.menu)
        ```
        """
        self._nodes[
            self._index_of(handle, "UI.hide", call_location())
        ].visible = False

    @always_inline
    def place[W: Copyable](mut self, handle: WidgetHandle[W], rect: Rectangle):
        """Move the widget `handle` names to `rect`, at the tree's next
        `update`: placed by hand, as if it had been added with `rect`. Inside
        a column, row, panel, or scroll area, `rect` is measured from it, as
        `add`'s is, and the widget then takes no room there, so the widgets
        after it close up. A widget placed by hand stays so: it doesn't go
        back into the stack. A `rect` whose `width` or `height` isn't more
        than 0 stops the program, and so does placing a `Space`, which has
        no `rect`.

        ```mojo
        # In `update`: the close button moves to the sign's top-left corner.
        self.ui.place(self.close, Rectangle((-105, 55), 24, 24))
        ```

        `rect` is measured from what the widget is in, while
        `ui[handle].rect` reads where it is on the canvas, so the two differ
        inside a container. To move a widget by where it is on the canvas,
        set its `rect` instead: `ui[handle].rect.position = point`. A `place`
        overrides a `rect` set in the same frame.
        """
        if not (rect.width > 0 and rect.height > 0):
            _stop(
                "UI.place",
                String(
                    "width and height must be more than 0, got width=",
                    rect.width,
                    ", height=",
                    rect.height,
                ),
                call_location(),
            )
        var index = self._index_of(handle, "UI.place", call_location())
        if self._describe(index).kind == _SPACE:
            _stop(
                "UI.place",
                "needs a widget with a rect: a Space has none",
                call_location(),
            )
        self._nodes[index].local = rect
        # what the program set its rect to since gives way
        self._nodes[index].laid = None
        self._nodes[index].sized_by_ui = False

    def _hidden(self, index: Int) -> Bool:
        """Whether the node at `index` is in a part of the tree that is
        hidden: it, or something it is inside."""
        var at = Optional[Int](index)
        while at:
            ref node = self._nodes[at.value()]
            if not node.shown():
                return True
            at = node.parent
        return False

    def _unselected(self, index: Int) -> Bool:
        """Whether the node at `index` is a page of `Tabs` whose tab isn't
        selected now, which the next layout keeps in its `unselected`."""
        ref node = self._nodes[index]
        if not node.placement.page:
            return False
        return (
            node.placement.page.value()
            != self._describe(node.parent.value()).selected
        )

    def _will_hide(self, index: Int) -> Bool:
        """Whether the node at `index` is hidden as of the next layout: as
        `_hidden`, but by the tabs selected now, so a page the program has
        just selected counts as shown."""
        var at = Optional[Int](index)
        while at:
            ref node = self._nodes[at.value()]
            if not node.visible or self._unselected(at.value()):
                return True
            at = node.parent
        return False

    # ----------------------------------------------------------- the look

    def color_scheme(self) -> ColorScheme:
        """The colour scheme its widgets are drawn in: the one set with
        `set_color_scheme(scheme)`, or else the canvas's,
        `canvas.color_scheme()`, as of its last `update`."""
        return self._color_scheme.or_else(self._canvas_color_scheme)

    def set_color_scheme(mut self, scheme: Optional[ColorScheme]):
        """Draw its widgets in `scheme`, whatever the canvas's is, such as
        one dark panel on a light screen; `None` follows the canvas's
        again."""
        self._color_scheme = scheme

    def font(self) -> Optional[Font]:
        """The font its widgets' text is drawn in: the one set with
        `set_font(font)`, or else the canvas's as of its last `update`;
        `None` for the packaged Noto Sans."""
        return self._font if self._font else self._canvas_font

    def set_font(mut self, font: Optional[Font]):
        """Draw its widgets' text in `font`, whatever the canvas's is;
        `None` follows the canvas's again. A widget's own style, or one set
        with `set_style`, can still name another.

        ```mojo
        # In `__init__`, building the `ui` field:
        ui.set_font(Font.load("fonts/Title.ttf"))
        ```
        """
        self._font = font

    def corner_radius(self) -> Float64:
        """How round its controls' corners are: 4 unless set. A panel and
        a popup are rounded twice as much, and a checkbox's box at most
        4.5, so `set_corner_radius(0)` squares everything."""
        return self._corner_radius

    @always_inline
    def set_corner_radius(mut self, radius: Number):
        """Round its controls' corners by `radius`. A negative or NaN radius
        stops the program."""
        _check_setting(
            "UI.set_corner_radius", "radius", Float64(radius), call_location()
        )
        self._corner_radius = Float64(radius)

    def spacing(self) -> Float64:
        """The gap a `Column` or `Row` leaves between its widgets unless
        given one, and half the inset of a panel's inside: 8 unless set."""
        return self._spacing

    @always_inline
    def set_spacing(mut self, spacing: Number):
        """Leave `spacing` between widgets unless a column or row is given
        its own gap. A negative or NaN spacing stops the program."""
        _check_setting(
            "UI.set_spacing", "spacing", Float64(spacing), call_location()
        )
        self._spacing = Float64(spacing)

    def control_height(self) -> Float64:
        """How tall a button, checkbox, slider, or text field is when the
        `UI` sizes it: 40 unless set."""
        return self._control_height

    @always_inline
    def set_control_height(mut self, height: Number):
        """Size its controls `height` tall. A height that isn't more than 0
        stops the program."""
        if not Float64(height) > 0:  # NaN included
            _stop(
                "UI.set_control_height",
                String("height must be more than 0, got ", Float64(height)),
                call_location(),
            )
        self._control_height = Float64(height)

    def focus_ring(self) -> FocusRing:
        """How the ring round a widget focused from the keyboard, a gamepad,
        or code is drawn."""
        return self._focus_ring

    @always_inline
    def set_focus_ring(mut self, ring: FocusRing):
        """Draw the focus ring as `ring` says. A negative or NaN thickness
        or gap stops the program."""
        var at = call_location()
        _check_setting("UI.set_focus_ring", "thickness", ring.thickness, at)
        _check_setting("UI.set_focus_ring", "gap", ring.gap, at)
        self._focus_ring = ring

    def is_cursors_enabled(self) -> Bool:
        """Whether the cursor changes over its widgets: the hand over one
        that can be clicked or dragged, and the I-beam over a text field,
        while it is hovered or held. Starts on. The cursor from
        `app.window.cursor()` shows everywhere else and takes precedence while
        it is `Cursor.HIDDEN` or the mouse is locked."""
        return self._cursors

    def set_cursors_enabled(mut self, enabled: Bool):
        """Switch the cursor changes over widgets on or off. Switch them
        off for a game that draws its own cursor. For a fixed choice,
        `enable_cursors()` and `disable_cursors()` read better."""
        self._cursors = enabled

    def enable_cursors(mut self):
        """Change the cursor over widgets again, as by default: the hand
        over one that can be clicked or dragged, the I-beam over a text
        field."""
        self.set_cursors_enabled(True)

    def disable_cursors(mut self):
        """Leave the cursor alone over widgets, for a game that draws its
        own cursor. `app.window.cursor()` then shows everywhere."""
        self.set_cursors_enabled(False)

    def is_tooltips_enabled(self) -> Bool:
        """Whether its widgets' tooltips show. Starts on."""
        return self._tooltips

    def set_tooltips_enabled(mut self, enabled: Bool):
        """Show every widget's tooltip, or none, keeping each widget's text
        for when they are switched on again, such as for a setting that
        turns tooltips off. For a fixed choice, `enable_tooltips()` and
        `disable_tooltips()` read better.

        ```mojo
        # In `update`: tooltips show while their box is ticked.
        self.ui.set_tooltips_enabled(self.ui[self.show_tooltips].checked)
        ```
        """
        self._tooltips = enabled

    def enable_tooltips(mut self):
        """Show its widgets' tooltips again, as by default."""
        self.set_tooltips_enabled(True)

    def disable_tooltips(mut self):
        """Show no tooltips, keeping each widget's text for
        `enable_tooltips()` to bring back."""
        self.set_tooltips_enabled(False)

    def state_layers(self) -> StateLayers:
        """How far a hovered, pressed, or dragged widget's colour steps."""
        return self._state_layers

    @always_inline
    def set_state_layers(mut self, layers: StateLayers):
        """Show widgets' states as `layers` says. A NaN step or fade stops
        the program; one past 0 or 1 is held there, and reads back so."""
        var at = call_location()
        _check_number("UI.set_state_layers", "hovered", layers.hovered, at)
        _check_number("UI.set_state_layers", "pressed", layers.pressed, at)
        _check_number("UI.set_state_layers", "dragged", layers.dragged, at)
        _check_number(
            "UI.set_state_layers",
            "disabled_content",
            layers.disabled_content,
            at,
        )
        _check_number(
            "UI.set_state_layers",
            "disabled_container",
            layers.disabled_container,
            at,
        )
        var kept = layers
        kept.hovered = clamp(layers.hovered, 0.0, 1.0)
        kept.pressed = clamp(layers.pressed, 0.0, 1.0)
        kept.dragged = clamp(layers.dragged, 0.0, 1.0)
        kept.disabled_content = clamp(layers.disabled_content, 0.0, 1.0)
        kept.disabled_container = clamp(layers.disabled_container, 0.0, 1.0)
        self._state_layers = kept

    def set_style(
        mut self,
        *,
        button: Optional[Style] = None,
        label: Optional[Style] = None,
        panel: Optional[Style] = None,
        slider_track: Optional[Style] = None,
        slider_active_track: Optional[Style] = None,
        slider_handle: Optional[Style] = None,
        checkbox_box: Optional[Style] = None,
        checkbox_checked_box: Optional[Style] = None,
        checkbox_tick: Optional[Style] = None,
        checkbox_text_style: Optional[Style] = None,
        text_field_container: Optional[Style] = None,
        text_field_focused_container: Optional[Style] = None,
        text_field_text_style: Optional[Style] = None,
        text_field_placeholder_style: Optional[Style] = None,
        text_field_caret: Optional[Style] = None,
        text_field_selection: Optional[Style] = None,
        scroll_area_track: Optional[Style] = None,
        scroll_area_thumb: Optional[Style] = None,
        progress_bar_track: Optional[Style] = None,
        progress_bar_active_track: Optional[Style] = None,
        switch_track: Optional[Style] = None,
        switch_on_track: Optional[Style] = None,
        switch_handle: Optional[Style] = None,
        switch_text_style: Optional[Style] = None,
        choice_group_circle: Optional[Style] = None,
        choice_group_selected_circle: Optional[Style] = None,
        choice_group_dot: Optional[Style] = None,
        choice_group_text_style: Optional[Style] = None,
        tabs_tab: Optional[Style] = None,
        tabs_selected_tab: Optional[Style] = None,
        tabs_indicator: Optional[Style] = None,
        tabs_divider: Optional[Style] = None,
        number_field_container: Optional[Style] = None,
        number_field_text_style: Optional[Style] = None,
        number_field_buttons: Optional[Style] = None,
        dropdown_container: Optional[Style] = None,
        dropdown_text_style: Optional[Style] = None,
        dropdown_list: Optional[Style] = None,
        dropdown_item_style: Optional[Style] = None,
        tooltip: Optional[Style] = None,
        picture: Optional[Style] = None,
    ):
        """Style every widget of a kind in it: each widget's own style sits
        over these, and these over the widget's defaults, field by field.

        Each keyword given replaces what an earlier call set for that kind,
        and a kind left out keeps it, so the styles can be set a few at a
        time. `Style()` clears a kind's style:

        ```mojo
        # In `__init__`, building the `ui` field:
        ui.set_style(button=Style(corner_radius=0))  # square buttons
        ui.set_style(slider_handle=Style(stroke=Color.ORANGE))  # buttons kept
        ui.set_style(button=Style())  # the buttons' defaults again
        ```
        """
        var styles = self._styles[].copy()
        if button:
            styles[_Styles.BUTTON] = button.value()
        if label:
            styles[_Styles.LABEL] = label.value()
        if panel:
            styles[_Styles.PANEL] = panel.value()
        if slider_track:
            styles[_Styles.SLIDER_TRACK] = slider_track.value()
        if slider_active_track:
            styles[_Styles.SLIDER_ACTIVE_TRACK] = slider_active_track.value()
        if slider_handle:
            styles[_Styles.SLIDER_HANDLE] = slider_handle.value()
        if checkbox_box:
            styles[_Styles.CHECKBOX_BOX] = checkbox_box.value()
        if checkbox_checked_box:
            styles[_Styles.CHECKBOX_CHECKED_BOX] = checkbox_checked_box.value()
        if checkbox_tick:
            styles[_Styles.CHECKBOX_TICK] = checkbox_tick.value()
        if checkbox_text_style:
            styles[_Styles.CHECKBOX_TEXT_STYLE] = checkbox_text_style.value()
        if text_field_container:
            styles[_Styles.TEXT_FIELD_CONTAINER] = text_field_container.value()
        if text_field_focused_container:
            styles[
                _Styles.TEXT_FIELD_FOCUSED
            ] = text_field_focused_container.value()
        if text_field_text_style:
            styles[
                _Styles.TEXT_FIELD_TEXT_STYLE
            ] = text_field_text_style.value()
        if text_field_placeholder_style:
            styles[
                _Styles.TEXT_FIELD_PLACEHOLDER_STYLE
            ] = text_field_placeholder_style.value()
        if text_field_caret:
            styles[_Styles.TEXT_FIELD_CARET] = text_field_caret.value()
        if text_field_selection:
            styles[_Styles.TEXT_FIELD_SELECTION] = text_field_selection.value()
        if scroll_area_track:
            styles[_Styles.SCROLL_AREA_TRACK] = scroll_area_track.value()
        if scroll_area_thumb:
            styles[_Styles.SCROLL_AREA_THUMB] = scroll_area_thumb.value()
        if progress_bar_track:
            styles[_Styles.PROGRESS_BAR_TRACK] = progress_bar_track.value()
        if progress_bar_active_track:
            styles[
                _Styles.PROGRESS_BAR_ACTIVE_TRACK
            ] = progress_bar_active_track.value()
        if switch_track:
            styles[_Styles.SWITCH_TRACK] = switch_track.value()
        if switch_on_track:
            styles[_Styles.SWITCH_ON_TRACK] = switch_on_track.value()
        if switch_handle:
            styles[_Styles.SWITCH_HANDLE] = switch_handle.value()
        if switch_text_style:
            styles[_Styles.SWITCH_TEXT_STYLE] = switch_text_style.value()
        if choice_group_circle:
            styles[_Styles.CHOICE_GROUP_CIRCLE] = choice_group_circle.value()
        if choice_group_selected_circle:
            styles[
                _Styles.CHOICE_GROUP_SELECTED_CIRCLE
            ] = choice_group_selected_circle.value()
        if choice_group_dot:
            styles[_Styles.CHOICE_GROUP_DOT] = choice_group_dot.value()
        if choice_group_text_style:
            styles[
                _Styles.CHOICE_GROUP_TEXT_STYLE
            ] = choice_group_text_style.value()
        if tabs_tab:
            styles[_Styles.TABS_TAB] = tabs_tab.value()
        if tabs_selected_tab:
            styles[_Styles.TABS_SELECTED_TAB] = tabs_selected_tab.value()
        if tabs_indicator:
            styles[_Styles.TABS_INDICATOR] = tabs_indicator.value()
        if tabs_divider:
            styles[_Styles.TABS_DIVIDER] = tabs_divider.value()
        if number_field_container:
            styles[
                _Styles.NUMBER_FIELD_CONTAINER
            ] = number_field_container.value()
        if number_field_text_style:
            styles[
                _Styles.NUMBER_FIELD_TEXT_STYLE
            ] = number_field_text_style.value()
        if number_field_buttons:
            styles[_Styles.NUMBER_FIELD_BUTTONS] = number_field_buttons.value()
        if dropdown_container:
            styles[_Styles.DROPDOWN_CONTAINER] = dropdown_container.value()
        if dropdown_text_style:
            styles[_Styles.DROPDOWN_TEXT_STYLE] = dropdown_text_style.value()
        if dropdown_list:
            styles[_Styles.DROPDOWN_LIST] = dropdown_list.value()
        if dropdown_item_style:
            styles[_Styles.DROPDOWN_ITEM_STYLE] = dropdown_item_style.value()
        if tooltip:
            styles[_Styles.TOOLTIP] = tooltip.value()
        if picture:
            styles[_Styles.PICTURE] = picture.value()
        self._styles = ArcPointer(styles^)

    def _theme(self) -> _Theme:
        """The look at the top level, outside any panel."""
        var colors = self.color_scheme()
        return _Theme(
            colors=colors,
            styles=self._styles,
            font=self.font(),
            corner_radius=self._corner_radius,
            spacing=self._spacing,
            control_height=self._control_height,
            state_layers=self._state_layers,
            focus_ring=self._focus_ring,
            surface=colors.surface,
            content=colors.on_surface,
        )

    # ------------------------------------------------------ every frame

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Update every widget, a parent before what is inside it, in the
        shared look: only the topmost widget under the pointer reacts to it.
        Call it before drawing the tree, in the same transform: it also finds
        each widget its place, and one it hasn't placed yet isn't drawn."""
        # The location crosses in a slot: passed as a local's address,
        # it crashed the stop that names the program's line.
        var location = Slot(call_location())
        var error = Slot(String())
        var ok = entry[_UpdateUI, "create_ui_update"]()(
            address(self),
            address(app),
            address(canvas),
            location.address(),
            _UI_LAYOUT,
            error.address(),
        )
        _ = location^  # passed by address only: kept alive past the call
        check(ok, error^)

    def _update(
        mut self, mut app: App, mut canvas: Canvas, at: SourceLocation
    ) raises:
        if self._claimant == 0:
            self._claimant = app.input._new_claimant()
        self._canvas_color_scheme = canvas.color_scheme()
        self._canvas_font = canvas._style.font
        var frame = app.time.frame_count()
        self._frame = frame
        self._drawing_request = app.time._drawing_request
        self._lay_out(canvas)
        # another tree holding the mouse: this one leaves it alone
        var topmost = Optional[Int](None)
        # the node whose tooltip the pointer is on: a label or progress bar
        # counts, though they don't take the pointer
        var pointed = Optional[Int](None)
        if not app.input._mouse._claim.held_by_other(self._claimant, frame):
            var pointer = canvas.to_local(app.input.mouse_position)
            topmost = self._topmost(pointer)
            pointed = self._tooltip_under(pointer, topmost)
        self._pointed_at = Bool(topmost)
        self._navigate(app, topmost)
        # what focus moved onto, or `scroll_to` named, brought into view
        # before any widget acts on where it is
        if self._reveal:
            var reveal = self._reveal.value()
            self._reveal = None
            if not self._nodes[reveal].removed and not self._hidden(reveal):
                if self._scroll_into_view(reveal, app, canvas):
                    self._lay_out(canvas)
        var wheel = Optional[Int](None)
        if app.input.mouse_wheel.y != 0:
            wheel = self._wheel_target(topmost)
        var theme = self._theme()
        var scrolled = False
        for root in self._roots.copy():
            if self._update_from(root, app, canvas, theme, topmost, wheel, at):
                scrolled = True
        # a scroll area the wheel or its thumb moved, or tabs that switched
        # their page: laid out again, to be drawn so this frame
        if self._select_pages() or scrolled:
            self._lay_out(canvas)
        self._place_tooltip(app, canvas, pointed)
        self._ask_for_cursor(app)
        self._claim(app)

    def wants_mouse(self, app: App) -> Bool:
        """Whether the mouse is the tree's this frame: the pointer is over
        one of its widgets, or one is held. A game checks it before using
        the mouse itself, so a click on a button doesn't also fire a weapon.
        It reads the tree's last `update`, and a tree not updated this frame
        or last, such as a menu that has closed, never wants it.

        ```mojo
        # In `update`, after the tree's `update`:
        if app.input.just_pressed(Mouse.LEFT) and not self.ui.wants_mouse(app):
            self.fire()
        ```
        """
        if not self._updated_lately(app):
            return False
        return self._pointed_at or self._holds_mouse()

    def wants_keyboard(self, app: App) -> Bool:
        """Whether the keyboard is the tree's this frame: a text field has
        focus, or a widget has focus from the keyboard or code, so keys act
        on it; and in the frame a key moved focus, or took away focus that
        took keys, such as Escape leaving a text field. Escape clearing the
        focus a click gave a button is left to the game. A game checks it
        before reading keys itself, so typing a name with W in it doesn't
        move the player. A tree not updated this frame or last never wants
        it.

        ```mojo
        # In `update`, after the tree's `update`:
        if (
            app.input.just_pressed(Key.ESCAPE)
            and not self.ui.wants_keyboard(app)
        ):
            app.window.close()
        ```
        """
        if not self._updated_lately(app):
            return False
        return self._holds_keys() or self._key_used

    def _updated_lately(self, app: App) -> Bool:
        return self._frame >= app.time.frame_count() - 1

    def _holds_keys(self) -> Bool:
        """Whether its focus takes keys: from the keyboard or code, or on a
        text field. Focus from a click on a button or from a gamepad
        doesn't."""
        if not self._focused:
            return False
        if self._focus_visible and not self._focus_from_gamepad:
            return True
        var node = self._describe(self._focused.value())
        return node.takes_typing or node.captures_keys

    def _captures(self) -> Bool:
        """Whether the focused widget takes every key and push itself, as an
        open dropdown does."""
        return (
            Bool(self._focused)
            and self._describe(self._focused.value()).captures_keys
        )

    def _ask_for_cursor(self, mut app: App):
        """Ask for the cursor of the widget the pointer is on or holds, if
        it wants one and the tree changes the cursor: the last in drawing
        order, which is the one hovered or held."""
        if not self._cursors:
            return
        var wanted = Optional[Cursor](None)
        for index in self._drawing_order():
            var cursor = self._describe(index).cursor
            if cursor:
                wanted = cursor
        if wanted:
            app.window._request_cursor(wanted.value())

    def _holds_mouse(self) -> Bool:
        """Whether one of its widgets is held."""
        for index in self._drawing_order():
            if self._describe(index).held:
                return True
        return False

    def _claim(self, mut app: App):
        """Claim the keyboard while its focus takes keys, and the mouse while
        one of its widgets is held, renewing the claims every frame, so
        another tree leaves them alone; let go of them otherwise. Say so
        when a key acted on the tree this frame, so the run's built-in
        actions leave it alone."""
        var frame = app.time.frame_count()
        if self._key_used:
            app.input._use_keys()
        if self._holds_keys():
            app.input._keyboard._claim.claim(self._claimant, frame)
        else:
            app.input._keyboard._claim.release(self._claimant)
        if self._holds_mouse():
            app.input._mouse._claim.claim(self._claimant, frame)
        else:
            app.input._mouse._claim.release(self._claimant)

    # ------------------------------------------------------------ enabled

    @always_inline
    def is_enabled[W: Copyable](self, handle: WidgetHandle[W]) -> Bool:
        """Whether the tree lets the widget `handle` names react: neither it
        nor anything it is inside is disabled. The widget's own `enabled`,
        which it has beside this, isn't counted."""
        return not self._disabled(
            self._index_of(handle, "UI.is_enabled", call_location())
        )

    @always_inline
    def set_enabled[
        W: Copyable
    ](mut self, handle: WidgetHandle[W], enabled: Bool):
        """Let the widget `handle` names, and everything inside it, react,
        or not: the widgets, labels, and pictures in a disabled part of the
        tree are drawn faded, take no focus, and let go of focus they have;
        a panel keeps its colour. Each widget's own `enabled` is kept,
        so enabling the part again restores it. `set_enabled` takes a
        condition; for a fixed choice, `enable` and `disable` read better."""
        self._nodes[
            self._index_of(handle, "UI.set_enabled", call_location())
        ].enabled = enabled

    @always_inline
    def enable[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Let the widget `handle` names, and everything inside it, react
        again, as it does unless disabled. Each widget's own `enabled` still
        applies. See `set_enabled`."""
        self._nodes[
            self._index_of(handle, "UI.enable", call_location())
        ].enabled = True

    @always_inline
    def disable[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Stop the widget `handle` names, and everything inside it, from
        reacting: drawn faded, taking no focus, and letting go of focus it
        has, its widgets' own `enabled` kept for `enable`. See
        `set_enabled`."""
        self._nodes[
            self._index_of(handle, "UI.disable", call_location())
        ].enabled = False

    def _disabled(self, index: Int) -> Bool:
        """Whether the node at `index` is in a part of the tree that is
        disabled: it, or something it is inside."""
        var at = Optional[Int](index)
        while at:
            ref node = self._nodes[at.value()]
            if not node.enabled:
                return True
            at = node.parent
        return False

    def _can_focus(self, index: Int) -> Bool:
        return (
            self._describe(index).focusable
            and not self._disabled(index)
            and not self._will_hide(index)
        )

    def _update_from(
        mut self,
        index: Int,
        mut app: App,
        mut canvas: Canvas,
        theme: _Theme,
        topmost: Optional[Int],
        wheel: Optional[Int],
        at: SourceLocation,
    ) raises -> Bool:
        """Update the widget at `index` in `theme`, then what is inside it,
        in the look of what it sits on; `wheel` is the scroll area the
        mouse wheel scrolls, if any. Gives back whether a scroll area among
        them moved. A hidden widget is updated as a
        disabled one, so it lets go and keeps no click or change from before
        it was hidden to report while it is."""
        var free = Bool(topmost) and topmost.value() == index
        var hidden = self._hidden(index)
        var focus = _Focus(
            in_tree=True,
            focused=False,
            keys=False,
            activated=False,
            push=Vector.ZERO,
            back=False,
            arrived=False,
            events_from=0,
        )
        if not hidden:
            focus = self._focus_for(index, app)
        var reply = _update_widget(
            self._widgets[index],
            app,
            canvas,
            theme,
            free=free and not hidden,
            focus=focus,
            disabled=hidden or self._disabled(index),
            wheel=Bool(wheel) and wheel.value() == index,
            at=at,
        )
        if reply.acted:
            # The program acts on a click or a change after `update`, too
            # late for this frame's drawing, so ask for the next frame to
            # show it, which an on-demand loop would otherwise run only for
            # the next event.
            app.time.request_frame()
        var scrolled = reply.scrolled
        for child in self._nodes[index].children.copy():
            if self._update_from(
                child, app, canvas, reply.theme, topmost, wheel, at
            ):
                scrolled = True
        return scrolled

    def _scroll_into_view(
        mut self, index: Int, mut app: App, mut canvas: Canvas
    ) raises -> Bool:
        """Scroll each scroll area the node at `index` is in, innermost
        first, by the least that brings it, as last placed, and the focus
        ring round it, inside the area's window. Gives back whether any
        moved."""
        var theme = self._theme()
        var shown = self._describe(index).rect.inset(-theme.ring_reach())
        var moved = False
        var at = self._nodes[index].parent
        while at:
            var area = at.value()
            var node = self._describe(area)
            if node.kind == _SCROLL_AREA:
                # measured in the window's own frame, where it is upright
                var window = _upright(node.rect)
                var seen = _in_frame(node.rect, shown).bounds()
                var offset = node.offset
                if seen.top() > window.top():
                    offset -= seen.top() - window.top()
                elif seen.bottom() < window.bottom():
                    offset += window.bottom() - seen.bottom()
                offset = min(max(offset, 0.0), node.room)
                if offset != node.offset:
                    self._widgets[area][ScrollArea].offset = offset
                    # the node moves up the window as far as the column does
                    shown = shown.move_by(
                        Vector(0, offset - node.offset).rotate(
                            node.rect.rotation
                        )
                    )
                    moved = True
            at = self._nodes[area].parent
        return moved

    def _tooltip_of(self, index: Optional[Int]) -> Optional[Int]:
        """The node whose tooltip shows for `index`: it, or the nearest node
        it is inside that has one. A page of `Tabs` shows that of what the
        tabs are in, since the tabs' own is for the strip."""
        var at = index
        while at:
            ref node = self._nodes[at.value()]
            if node.tooltip:
                return at
            at = node.parent
            if at and node.placement.page:
                at = self._nodes[at.value()].parent
        return None

    def _place_tooltip(
        mut self,
        mut app: App,
        mut canvas: Canvas,
        under: Optional[Int],
    ) raises:
        """Work out this frame's tooltip: the one the pointer has rested on
        for `_TOOLTIP_DELAY`, unless a press hid it, or else the focused
        widget's while its focus shows from the keyboard or a gamepad.
        `under` is the node whose tooltip the pointer is on, from
        `_tooltip_under`. None shows while tooltips are switched off, or
        while a popup is open, which it would cover."""
        self._tip = None
        if not self._tooltips:
            # switched on again, the pointer rests a moment before one shows
            self._tip_node = None
            return
        var now = app.time.real_elapsed
        var pointed = self._tooltip_of(under)
        var same = Bool(pointed) == Bool(self._tip_node) and (
            not pointed or pointed.value() == self._tip_node.value()
        )
        if not same:
            self._tip_node = pointed
            self._tip_since = now
            self._tip_dismissed = False
        if app.input.just_pressed(Mouse.LEFT):
            self._tip_dismissed = True
        if self._popup_owner():
            return
        var shown = Optional[Int](None)
        var due = self._tip_since + _TOOLTIP_DELAY
        if pointed and not self._tip_dismissed and now < due:
            # resting on it sends no events: wake an on-demand loop to show it
            app.time._request_frame_at(due)
        if pointed and not self._tip_dismissed and now >= due:
            shown = pointed
        elif self._focused and self._focus_visible:
            shown = self._tooltip_of(self._focused)
        if not shown or self._hidden(shown.value()):
            return
        var index = shown.value()
        var text = self._nodes[index].tooltip.value()
        var look = self._theme().tooltip()
        var width = _measure(canvas, text, look.text) + 2 * _TOOLTIP_PADDING
        var height = _measure_height(canvas, text, look.text) + _TOOLTIP_PADDING
        var widget = self._describe(index).rect
        # below the widget in its own frame, or above it where that sticks
        # out of the canvas less, turned with it
        var upright = _upright(widget)
        var radius = look.box.corner_radius
        var below = _turned(
            widget,
            Rectangle(
                Point(
                    upright.position.x,
                    upright.bottom() - _TOOLTIP_GAP - height / 2,
                ),
                width,
                height,
                corner_radius=radius,
            ),
        )
        var above = _turned(
            widget,
            Rectangle(
                Point(
                    upright.position.x,
                    upright.top() + _TOOLTIP_GAP + height / 2,
                ),
                width,
                height,
                corner_radius=radius,
            ),
        )
        var visible = _visible(canvas)
        var box = below^
        var below_out = _sticks_out(box, visible)
        if below_out > 0 and _sticks_out(above, visible) < below_out:
            box = above^
        # kept inside the canvas from side to side
        var bounds = box.bounds()
        var nudge = 0.0
        if bounds.left() < visible.left():
            nudge = visible.left() - bounds.left()
        elif bounds.right() > visible.right():
            nudge = max(
                visible.right() - bounds.right(), visible.left() - bounds.left()
            )
        box = box.move_by(Vector(nudge, 0))
        self._tip = _Tooltip(text, box^, ArcPointer(look^))

    def _wheel_target(self, topmost: Optional[Int]) -> Optional[Int]:
        """The scroll area the mouse wheel scrolls: the innermost of those
        under the pointer whose column is taller than it, if any. None while
        a widget has a popup open, such as a dropdown's list: the wheel is
        the popup's, and scrolling what is beneath would move its owner
        out from under it."""
        if topmost and self._describe(topmost.value()).popup:
            return None
        var at = topmost
        while at:
            var node = self._describe(at.value())
            if node.kind == _SCROLL_AREA and node.overflows:
                return at
            at = self._nodes[at.value()].parent
        return None

    def _tooltip_under(
        self, pointer: Point, topmost: Optional[Int]
    ) -> Optional[Int]:
        """The node whose tooltip shows for `pointer`, given `topmost`, the
        widget that reacts to it. Going down the drawing order from the top,
        the first node under the pointer with a tooltip of its own, so a
        label or a progress bar shows its own; but no further than
        `topmost`, which shows its own or the one of what it is inside. A
        label without one over a button so lets the button's show."""
        if topmost and self._describe(topmost.value()).popup:
            return self._tooltip_of(topmost)
        var order = self._drawing_order()
        var i = len(order) - 1
        while i >= 0:
            var index = order[i]
            if topmost and index == topmost.value():
                return self._tooltip_of(topmost)
            if (
                self._nodes[index].tooltip
                and self._describe(index).hit(pointer)
                and self._shows(index, pointer)
            ):
                return index
            i -= 1
        return None

    def _topmost(self, pointer: Point) -> Optional[Int]:
        """The widget drawn last of those the pointer is over, of the ones
        that take the pointer: the one that reacts to it."""
        # an open popup takes every pointer, so a click anywhere else only
        # closes it
        var popup = self._popup_owner()
        if popup:
            return popup
        var order = self._drawing_order()
        var i = len(order) - 1
        while i >= 0:
            var node = self._describe(order[i])
            if (
                node.takes_pointer
                and node.hit(pointer)
                and self._shows(order[i], pointer)
            ):
                return order[i]
            i -= 1
        return None

    def _popup_owner(self) -> Optional[Int]:
        """The widget with a popup open, such as a dropdown with its list
        open: the last in drawing order, if several do."""
        var owner = Optional[Int](None)
        for index in self._drawing_order():
            if self._describe(index).popup:
                owner = index
        return owner

    def _drawing_order(self) -> List[Int]:
        """Every widget shown, a parent before what is inside it: the order
        they are drawn in. A hidden part of the tree is left out."""
        var order = List[Int](capacity=len(self._nodes))
        var pending = List[Int]()
        var r = len(self._roots) - 1
        while r >= 0:
            pending.append(self._roots[r])
            r -= 1
        while pending:
            var index = pending.pop()
            if not self._nodes[index].shown():
                continue  # hidden, with everything inside it
            order.append(index)
            ref children = self._nodes[index].children
            var c = len(children) - 1
            while c >= 0:
                pending.append(children[c])
                c -= 1
        return order^

    def draw(self, mut canvas: Canvas):
        # `draw` can't raise, as `Drawable` asks, so a library that
        # can't draw this `UI` ends the program, with the message `update`
        # would have raised.
        var message: String
        try:
            if entry[_DrawUI, "create_ui_draw"]()(
                address(self), address(canvas), _UI_LAYOUT
            ):
                return
            message = DIFFERENT_VERSION
        except e:
            message = String(e)
        abort(message)

    def _draw_here(self, mut canvas: Canvas):
        for root in self._roots:
            self._draw_from(root, canvas)
        # what widgets draw over everything, such as an open dropdown's
        # list, outside any scroll area's window
        for index in self._drawing_order():
            if self._describe(index).popup:
                _draw_popup(self._widgets[index], canvas)
        # the focus ring last, so nothing covers it, and no further than
        # the scroll areas it is in show
        if (
            self._focused
            and self._focus_visible
            and not self._hidden(self._focused.value())
            and self._laid_out(self._focused.value())
        ):
            self._draw_ring_in(
                self._nodes[self._focused.value()].clips.copy(), 0, canvas
            )
        # the tooltip over everything, the ring included
        if self._tip:
            ref tip = self._tip.value()
            with canvas._with_style(tip.look[].box):
                canvas.draw(tip.rect)
            with canvas._with_style(tip.look[].text):
                # upright in the box's own frame, so it turns with the box
                with canvas.transform(_frame_transform(tip.rect)):
                    canvas.draw(Text(tip.text, tip.rect.position))

    def _draw_from(self, index: Int, mut canvas: Canvas):
        """Draw the node at `index`, then what is inside it, in drawing
        order; what is inside a scroll area only in its window. A hidden
        node is left out, with what is inside it, and so is one shown or
        added since the last layout, which has no place yet: `draw` then asks
        for the frame that lays it out, which an on-demand loop would
        otherwise run only for the next event."""
        if not self._nodes[index].shown():
            return
        if self._laid_out(index):
            _draw_widget(self._widgets[index], canvas)
        else:
            self._ask_for_layout()
        if not self._nodes[index].placed:
            return
        var node = self._describe(index)
        if node.kind == _SCROLL_AREA:
            with canvas.clip(node.rect):
                for child in self._nodes[index].children:
                    self._draw_from(child, canvas)
        else:
            for child in self._nodes[index].children:
                self._draw_from(child, canvas)

    def _ask_for_layout(self):
        """Ask for a frame after the one it was last updated in, for its next
        `update` to lay it out. Drawn in a later frame without an `update`, it
        asks for nothing: the program may never update it again, and an
        on-demand loop would run without waiting."""
        if self._drawing_request:
            ref request = self._drawing_request.value()[]
            request = max(request, self._frame)

    def _laid_out(self, index: Int) -> Bool:
        """Whether the widget at `index` is where the last layout placed it:
        not when it was hidden then, nor when the program has since put a new
        widget with no rect in its place."""
        return (
            self._nodes[index].placed and self._describe(index).rect != _UNSIZED
        )

    def _draw_ring_in(
        self, clips: List[Rectangle], at: Int, mut canvas: Canvas
    ):
        """Draw the ring round the focused widget, clipped to each of
        `clips` from the one counted `at`, one inside another."""
        if at == len(clips):
            self._draw_ring(canvas)
            return
        with canvas.clip(clips[at]):
            self._draw_ring_in(clips, at + 1, canvas)

    def _shows(self, index: Int, point: Point) -> Bool:
        """Whether the node at `index` shows at `point`: inside every window
        of the scroll areas it is in."""
        for window in self._nodes[index].clips:
            if not window.contains(point):
                return False
        return True

    def _draw_ring(self, mut canvas: Canvas):
        """Draw the ring round the focused widget."""
        var node = self._describe(self._focused.value())
        var gap = self._focus_ring.gap
        with canvas._with_style(self._theme().ring()):
            if node.ring:
                ref shape = node.ring.value()
                var ring = shape.copy()
                ring.width += 2 * gap
                ring.height += 2 * gap
                ring.corner_radius = shape.corner_radius + gap
                canvas.draw(ring)
            elif node.ring_circle:
                ref circle = node.ring_circle.value()
                canvas.draw(Circle(circle.position, circle.radius + gap))

    # --------------------------------------------------------------- focus

    @always_inline
    def set_tooltip[
        W: Copyable
    ](mut self, handle: WidgetHandle[W], text: Optional[String]):
        """Show `text` near the widget `handle` names while the pointer
        rests on it for half a second, or at once while it has focus from
        the keyboard or a gamepad; `None` takes its tooltip away. Any
        widget can have one, a label or a progress bar included.

        ```mojo
        # In `__init__`, after adding the `difficulty` choice group:
        ui.set_tooltip(difficulty, "How hard the enemies hit")
        ```

        A tooltip is drawn over everything, below the widget or above it
        where that leaves more room, and a press of the mouse hides it
        until the pointer leaves the widget. It never takes the pointer.
        """
        self._nodes[
            self._index_of(handle, "UI.set_tooltip", call_location())
        ].tooltip = text

    @always_inline
    def tooltip[W: Copyable](self, handle: WidgetHandle[W]) -> Optional[String]:
        """The text of the widget's tooltip, if it has one."""
        return self._nodes[
            self._index_of(handle, "UI.tooltip", call_location())
        ].tooltip

    @always_inline
    def scroll_to[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Scroll each scroll area the widget `handle` names is in by the
        least that shows all of it, as moving focus onto it with Tab would.
        It takes effect at the tree's next `update`.

        ```mojo
        # In `update`: show the level just unlocked.
        if self.unlocked:
            self.ui.scroll_to(self.levels[self.next_level])
        ```
        """
        self._reveal = self._index_of(handle, "UI.scroll_to", call_location())

    @always_inline
    def focus[W: Copyable](mut self, handle: WidgetHandle[W]):
        """Give the widget `handle` names focus, with its ring showing, as
        Tab would: a dialog gives its first field focus as it opens. A
        widget that can't take focus, such as a label, takes nothing."""
        var index = self._index_of(handle, "UI.focus", call_location())
        if self._can_focus(index):
            self._focus_on(index, visible=True, from_gamepad=False)

    def clear_focus(mut self):
        """Take focus away from whatever has it, as Escape does."""
        self._focused = None
        self._focus_visible = False
        self._focus_from_gamepad = False

    @always_inline
    def is_focused[W: Copyable](self, handle: WidgetHandle[W]) -> Bool:
        """Whether the widget `handle` names has focus."""
        var index = self._index_of(handle, "UI.is_focused", call_location())
        return Bool(self._focused) and self._focused.value() == index

    def _focus_on(mut self, index: Int, *, visible: Bool, from_gamepad: Bool):
        self._focused = index
        self._focus_visible = visible
        self._focus_from_gamepad = from_gamepad
        # focus that shows is brought into view; a click's is in view already
        if visible:
            self._reveal = index

    def _navigate(mut self, mut app: App, topmost: Optional[Int]):
        """Move focus for this frame's input, before any widget acts, by
        the built-in `UI_` actions, which name the keys and buttons below
        unless the program rebound them: away for Escape, a gamepad's east
        button, or a click on nothing focusable; onto a clicked widget;
        along for Tab; and towards an arrow, while keys act on the focus,
        or a gamepad's push. First, though, do what a widget was asked for
        itself, such as `ui[field].focus()`, as `ui.focus` would. Then
        switch typing on while a text field has focus."""
        self._take_focus_requests()
        app.input._grow_actions(len(app.input._gamepads._slots))
        var arrow = _arrow_push(app)
        self._direction_typed = arrow != Vector.ZERO
        self._accepted_by_keys = _keys(app, Action.UI_ACCEPT).just_pressed
        self._accepted_by_pad = _pad(
            app, self._player, Action.UI_ACCEPT
        ).just_pressed
        ref keyboard = app.input._keyboard
        var frame = app.time.frame_count()
        var keyboard_taken = keyboard._claim.held_by_other(
            self._claimant, frame
        )
        var mouse_taken = app.input._mouse._claim.held_by_other(
            self._claimant, frame
        )
        self._key_used = False
        if keyboard_taken and self._holds_keys():
            self.clear_focus()  # another tree has taken the keyboard
        if self._focused and not self._can_focus(self._focused.value()):
            self.clear_focus()  # disabled, or no longer a widget that can
        self._back = False
        if (
            self._focused
            and _keys(app, Action.UI_BACK).just_pressed
            and not keyboard_taken
        ):
            # Focus a click gave a button takes no keys, so Escape clearing it
            # is left for the program too, such as to pause.
            if self._holds_keys():
                self._key_used = True
            if self._captures():
                self._back = True  # for the widget to back out of
            else:
                self.clear_focus()
        if app.input.just_pressed(Mouse.LEFT) and not mouse_taken:
            if topmost and self._can_focus(topmost.value()):
                self._focus_on(
                    topmost.value(), visible=False, from_gamepad=False
                )
            else:
                self.clear_focus()  # a click on nothing, or on a panel
        var previous = _keys(app, Action.UI_PREVIOUS).typed
        if (
            previous or _keys(app, Action.UI_NEXT).typed
        ) and not keyboard_taken:
            self._key_used = True
            self._tab(backwards=previous)
        self._arrow_moved = False
        if not keyboard_taken and self._holds_keys():
            if arrow != Vector.ZERO and not self._takes_arrow(arrow):
                self._move_focus(arrow, from_gamepad=False)
                self._key_used = True
                self._arrow_moved = True
                self._events_from = _after_arrow(app, arrow)
        var push = _pad_push(app, self._player, self._pad_repeat)
        self._pad_move = push
        if self._pad_repeat.direction != Vector.ZERO:
            # A held button or stick sends no events, so an on-demand loop
            # is woken for the repeat.
            app.time._request_frame_at(self._pad_repeat.next)
        if _pad(app, self._player, Action.UI_BACK).just_pressed:
            if self._captures():
                self._back = True
            else:
                self.clear_focus()  # back out, as Escape does
        elif push != Vector.ZERO:
            if not self._focused or not self._takes_push(
                self._focused.value(), push
            ):
                self._move_focus(push, from_gamepad=True)
                # what focus lands on doesn't also take the push
                self._pad_move = Vector.ZERO
            elif not self._focus_visible:
                # focus a click gave shows from here on, so the widget takes
                # the push
                self._focus_on(
                    self._focused.value(), visible=True, from_gamepad=True
                )
        if self._focused and self._describe(self._focused.value()).takes_typing:
            app.input._request_text_input()

    def _take_focus_requests(mut self):
        """Give focus to a widget the program asked for it, as `ui.focus`
        does, and take it from one asked to let go."""
        for index in self._drawing_order():
            var request = self._describe(index).focus_request
            if not request:
                continue
            if request.value():
                if self._can_focus(index):
                    self._focus_on(index, visible=True, from_gamepad=False)
            elif self._focused and self._focused.value() == index:
                self.clear_focus()

    def _focusable(self) -> List[Int]:
        """The widgets that can take focus, in the order they are drawn:
        the order Tab goes through them."""
        var focusable = List[Int]()
        for index in self._drawing_order():
            if self._can_focus(index):
                focusable.append(index)
        return focusable^

    def _tab(mut self, backwards: Bool):
        """Move focus to the next widget that can take it, or the previous
        one `backwards`; from no focus, to the first or the last. The order
        wraps round."""
        var order = self._focusable()
        if not order:
            return
        var at = -1
        if self._focused:
            for i in range(len(order)):
                if order[i] == self._focused.value():
                    at = i
                    break
        var next: Int
        if at == -1:
            next = len(order) - 1 if backwards else 0
        elif backwards:
            next = (at - 1 + len(order)) % len(order)
        else:
            next = (at + 1) % len(order)
        self._focus_on(order[next], visible=True, from_gamepad=False)

    def _takes_arrow(self, arrow: Vector) -> Bool:
        """Whether the focused widget takes `arrow` itself rather than
        letting it move focus: a text field takes every arrow, for its
        caret, and a widget the arrows along an axis it adjusts, as a
        slider takes left and right to step it."""
        var node = self._describe(self._focused.value())
        return (
            node.takes_typing
            or node.captures_keys
            or node.arrow_axis.dot(arrow) != 0
        )

    def _takes_push(self, index: Int, direction: Vector) -> Bool:
        """Whether the node at `index` takes a gamepad's push in `direction`
        itself, along its `push_axis`, rather than letting it move focus."""
        var node = self._describe(index)
        return node.captures_keys or node.push_axis.dot(direction) != 0

    def _move_focus(mut self, direction: Vector, *, from_gamepad: Bool):
        """Move focus to the nearest widget in `direction`, judged from where
        the widgets are; from no focus, to the first."""
        var order = self._focusable()
        var centres = List[Point]()
        for index in order:
            centres.append(self._describe(index).rect.position)
        var at = Optional[Point](None)
        if self._focused:
            at = self._describe(self._focused.value()).rect.position
        var best = _nearest(at, direction, centres)
        if best:
            self._focus_on(
                order[best.value()], visible=True, from_gamepad=from_gamepad
            )

    def _focus_for(mut self, index: Int, app: App) -> _Focus:
        """What the tree's focus means for the node at `index` this
        frame."""
        var focused = Bool(self._focused) and self._focused.value() == index
        var shown = focused and self._focus_visible
        # a widget that captures the keys has them however it got focus,
        # such as a dropdown opened by a click
        var captures = focused and self._describe(index).captures_keys
        ref keyboard = app.input._keyboard
        var keyboard_free = not keyboard._claim.held_by_other(
            self._claimant, app.time.frame_count()
        )
        var keys = (
            (shown and not self._focus_from_gamepad or captures)
            and keyboard_free
            and not self._arrow_moved
        )
        if keys and (
            self._accepted_by_keys
            or self._direction_typed
            or keyboard.just_pressed(Key.HOME)
            or keyboard.just_pressed(Key.END)
        ):
            self._key_used = True
        var activated = (keys and self._accepted_by_keys) or (
            (shown or captures) and self._accepted_by_pad
        )
        return _Focus(
            in_tree=True,
            focused=focused,
            keys=keys,
            activated=activated,
            push=self._pad_move if shown or captures else Vector.ZERO,
            back=focused and self._back,
            arrived=focused and self._arrow_moved,
            events_from=self._events_from if self._arrow_moved else 0,
        )

    def _describe(self, index: Int) -> _Description:
        """What layout and hit-testing need to know about the node at
        `index`."""
        return _describe_widget(self._widgets[index])

    # -------------------------------------------------------------- layout

    def _lay_out(mut self, mut canvas: Canvas) raises:
        """Take in the rects the program set since the last layout, size
        every widget, from what is inside it outwards, then place them, from
        the top level inwards."""
        self._check_tree()
        _ = self._select_pages()
        _lay_out_tree(
            self._nodes,
            self._widgets,
            self._roots,
            self._drawing_order(),
            canvas,
            self._theme(),
        )

    def _select_pages(mut self) -> Bool:
        """Show each page of `Tabs` whose tab is selected, and hide the
        others. Gives back whether any page was shown or hidden."""
        var changed = False
        for index in range(len(self._nodes)):
            if self._nodes[index].removed:
                continue
            var unselected = self._unselected(index)
            if self._nodes[index].unselected != unselected:
                self._nodes[index].unselected = unselected
                changed = True
        return changed


def _new_ui_ids() -> Atomic[Int64]:
    return Atomic[Int64](0)


comptime _UI_IDS = _Global["create_ui_ids", _new_ui_ids]
"""Process-wide counter behind `UI._identity`: an address would come round
again once a `UI` is dropped, and its stale handles would pass for a later
one's."""


def _next_ui_id() -> Int:
    """The next never-yet-used `UI` identity. Starts at 1, so 0 stays free
    for a `UI` with no widgets yet."""
    try:
        return Int(_UI_IDS.get_or_create_ptr()[].fetch_add(1)) + 1
    except e:
        # The runtime could not allocate the process-wide counter.
        abort(
            String("create: cannot allocate the UI identity counter (", e, ")")
        )


def _check_setting(
    subject: StaticString,
    name: StaticString,
    value: Float64,
    at: SourceLocation,
):
    """Stops on a setting below 0, or NaN."""
    if not value >= 0:  # NaN included
        _stop(subject, String(name, " must be 0 or more, got ", value), at)


def _check_number(
    subject: StaticString,
    name: StaticString,
    value: Float64,
    at: SourceLocation,
):
    """Stops on NaN."""
    if isnan(value):
        _stop(subject, String(name, " must be a number, got ", value), at)


@fieldwise_init
struct _TreeFault[origin: Origin[mut=False]](Writable):
    """What disagrees in a `UI` tree's links, worked out only when written:
    `_check_tree`'s message, which a `debug_assert` writes only when it
    fails."""

    var _ui: Pointer[UI, Self.origin]

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self._ui[]._tree_fault().or_else(String("none found")))


def _drop(mut indices: List[Int], index: Int):
    """Take `index` out of `indices`, where it is once."""
    for i in range(len(indices)):
        if indices[i] == index:
            _ = indices.pop(i)
            return
