"""Internal: an SVG document read into a `Drawing`'s parts.

The tree is walked once, in document order. Each group's transform,
opacity, and inherited properties pass down to the elements inside it, and
each shape becomes a `_DrawingPart` with its geometry already mapped through
its transforms and into Create's coordinates: centred on the view box's
centre, y up. See the `drawing` README's "Drawings" for the whole route.
"""

from std.collections import Dict
from std.math import inf, sqrt
from create.color import Color
from create.data import XML
from create.geometry import FillRule, Path, Rectangle, Shape
from create.math import Point, Transform, Vector
from .canvas import Canvas
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap
from .stroke_dash import StrokeDash, _MAX_LENGTHS
from .stroke_join import StrokeJoin
from .style import Style
from ._svg_path import (
    _PathBuilder,
    _Subpath,
    _arc_to,
    _filled,
    _parse_path_data,
    _parse_points,
)
from ._svg_css import (
    _CSSRule,
    _Declaration,
    _collect_stylesheets,
    _parse_declarations,
)
from ._svg_gradient import _SVGGradient, _fitted
from ._svg_scan import _Scanner
from ._svg_values import _matrix, _parse_color, _parse_length, _parse_transform


struct _DrawingPart(Copyable, Movable):
    """One shape of a drawing, with how it is painted.

    `shape` is every subpath closed, for the fill and for `contains`. When
    any subpath is open, the stroke follows each subpath on its own, since
    a stroke follows an open subpath without closing it: `open` holds the
    open ones and `closed` the closed ones, each as a shape of its own,
    built once here rather than every frame. Both are empty when every
    subpath is closed, and the shape's own outline is stroked. The paint is kept as the file gives it, and `restyle` builds
    the styles the canvas draws with from it."""

    var shape: Shape
    var open: List[Path]
    var closed: List[Shape]
    var fill: Optional[Color]
    var fill_gradient: Optional[_SVGGradient]
    """The gradient the fill takes instead of `fill`, if any."""
    var stroke: Optional[Color]
    var thickness: Float64
    var cap: StrokeCap
    var join: StrokeJoin
    var dash: List[Float64]
    """The dash pattern's lengths, on and off in turn, an even number of
    them; empty for a solid stroke."""
    var dash_offset: Float64
    var ids: List[String]
    """The element's `id` and those of the elements around it."""
    var style: Style
    """Fill and stroke, for a part with no open subpath."""
    var fill_style: Style
    """The fill alone, for a part with an open subpath."""
    var stroke_style: Style
    """The stroke alone, for a part with an open subpath."""

    def __init__(
        out self,
        var shape: Shape,
        var open: List[Path],
        var closed: List[Shape],
        fill: Optional[Color],
        var fill_gradient: Optional[_SVGGradient],
        stroke: Optional[Color],
        thickness: Float64,
        cap: StrokeCap,
        join: StrokeJoin,
        var dash: List[Float64],
        dash_offset: Float64,
        var ids: List[String],
    ):
        self.shape = shape^
        self.open = open^
        self.closed = closed^
        self.fill = fill
        self.fill_gradient = fill_gradient^
        self.stroke = stroke
        self.thickness = thickness
        self.cap = cap
        self.join = join
        self.dash = dash^
        self.dash_offset = dash_offset
        self.ids = ids^
        self.style = Style()
        self.fill_style = Style()
        self.stroke_style = Style()
        self.restyle()

    def restyle(mut self):
        """Build the styles from the paint. Each sets every part of a style
        that a file decides, so the canvas's own style shows through only
        in what the file has no say in, such as opacity and tint."""
        var stroked = self.stroke and self.thickness > 0.0
        var base = Style(
            fill=self.fill.or_else(Color.BLACK),
            fill_enabled=Bool(self.fill) or Bool(self.fill_gradient),
            stroke=self.stroke.or_else(Color.BLACK),
            stroke_enabled=stroked,
            stroke_thickness=self.thickness,
            stroke_alignment=StrokeAlign.CENTER,
            stroke_cap=self.cap,
            stroke_join=self.join,
            stroke_dash=self._stroke_dash(),
            corner_radius=0,
        )
        if self.fill_gradient:
            base = base.with(
                fill=_fitted(self.fill_gradient.value(), self.shape.bounds())
            )
        self.style = base
        self.fill_style = base.with(stroke_enabled=False)
        self.stroke_style = base.with(fill_enabled=False)

    def _stroke_dash(self) -> StrokeDash:
        """The dash pattern as a `StrokeDash`, cut to the four pairs of
        lengths one holds."""
        var dash = StrokeDash.SOLID
        var n = min(len(self.dash), _MAX_LENGTHS)
        for i in range(n):
            dash._lengths[i] = self.dash[i]
        dash._count = n
        dash._offset = self.dash_offset
        return dash

    def paints(self) -> Bool:
        """Whether it has a fill or a stroke to draw. An editor may add a
        shape with neither, to hold a place or a margin."""
        return (
            Bool(self.fill)
            or Bool(self.fill_gradient)
            or (Bool(self.stroke) and self.thickness > 0.0)
        )

    def mapped(self, t: Transform, factor: Float64) -> Self:
        """It with its geometry mapped by `t`, which scales lengths by
        `factor`, and its stroke scaled with it."""
        var part = self.copy()
        part.shape = self.shape._mapped(t)
        for ref path in part.open:
            path = path._mapped(t)
        for ref shape in part.closed:
            shape = shape._mapped(t)
        if factor != 1.0:
            part.thickness *= factor
            for ref length in part.dash:
                length *= factor
            part.dash_offset *= factor
        if part.fill_gradient:
            ref g = part.fill_gradient.value()
            g.to_world = t @ g.to_world
        if factor != 1.0 or part.fill_gradient:
            part.restyle()  # a length scaled, or the gradient's box moved
        return part^

    def draw(self, mut canvas: Canvas):
        if len(self.open) == 0:
            canvas.draw(self.shape, style=self.style)
            return
        canvas.draw(self.shape, style=self.fill_style)
        for shape in self.closed:
            canvas.draw(shape, style=self.stroke_style)
        for path in self.open:
            canvas.draw(path, style=self.stroke_style)


comptime _INHERITED = [
    "fill",
    "fill-opacity",
    "fill-rule",
    "stroke",
    "stroke-opacity",
    "stroke-width",
    "stroke-linecap",
    "stroke-linejoin",
    "stroke-dasharray",
    "stroke-dashoffset",
    "color",
    "visibility",
]
"""The properties an element passes down to the elements inside it."""

comptime _OWN = ["opacity", "display", "stop-color", "stop-opacity"]
"""The properties that apply to the element alone."""

comptime _SKIPPED = [
    "defs",
    "symbol",
    "clipPath",
    "mask",
    "pattern",
    "marker",
    "text",
    "image",
    "style",
    "title",
    "desc",
    "metadata",
    "foreignObject",
    "linearGradient",
    "radialGradient",
    "filter",
    "script",
    "use",
]
"""The elements left out, with everything inside them."""


def _local_name(name: String) -> String:
    """`name` without its namespace's prefix: `svg:path` is `path`."""
    guard case .some(at) = name.rfind(":") else:
        return name
    return String(name[byte = at + 1 :])


def _is_inherited(name: String) -> Bool:
    for n in materialize[_INHERITED]():
        if n == name:
            return True
    return False


def _is_property(name: String) -> Bool:
    if _is_inherited(name):
        return True
    for n in materialize[_OWN]():
        if n == name:
            return True
    return False


def _accepted(name: String, value: String) -> Bool:
    """Whether `name` is a property that is read, and `value` one it can
    take. CSS leaves out a declaration whose value it can't read, so an
    earlier one, or the inherited value, stands; so does this. `inherit`,
    `initial`, and `unset` are taken by an inherited property, which
    `_Reader.enter` reads them for, and left out of the others."""
    if not _is_property(name):
        return False
    if value == "inherit" or value == "initial" or value == "unset":
        return _is_inherited(name)
    try:
        if name == "fill" or name == "stroke":
            var paint = value
            if _url(paint):
                paint = _fallback(paint)
                if paint.byte_length() == 0:
                    return True
            _ = _parse_color(paint, Color.BLACK)
        elif name == "color" or name == "stop-color":
            _ = _parse_color(value, Color.BLACK)
        elif name.endswith("opacity"):
            _ = _fraction(value)
    except:
        return False
    return True


def _declared(
    element: XML, sheet: List[_CSSRule]
) raises -> Dict[String, String]:
    """The properties `element` sets itself, by CSS's cascade: its
    presentation attributes; then the style sheet's matching rules, by
    specificity and then order; then its `style` attribute; then the
    sheet's `!important` declarations, and the `style` attribute's
    last."""
    var props = Dict[String, String]()
    for name in element.attributes():
        var value = String(element.string(name).strip())
        if _accepted(name, value):
            props[name] = value^
    var inline = List[_Declaration]()
    if element.has_attribute("style"):
        inline = _parse_declarations(element.string("style"))
    if len(sheet) == 0:
        for d in inline:
            if _accepted(d.name, d.value):
                props[d.name] = d.value
        return props^
    var name = _local_name(element.name())
    var id = String()
    if element.has_attribute("id"):
        id = element.string("id")
    var classes = List[String]()
    if element.has_attribute("class"):
        for c in element.string("class").split():
            classes.append(String(c))
    # Each matching declaration, in the sheet's order, keyed by its rule's
    # specificity.
    var keys = List[Int]()
    var matched = List[_Declaration]()
    for r in range(len(sheet)):
        ref rule = sheet[r]
        var best = -1
        for selector in rule.selectors:
            if selector.matches(name, id, classes):
                best = max(best, selector.specificity())
        if best < 0:
            continue
        for d in range(len(rule.declarations)):
            keys.append(best)
            matched.append(rule.declarations[d].copy())
    # Insertion sort, which is stable, so declarations of equal
    # specificity keep the sheet's order. A sheet matches few rules to one
    # element.
    for i in range(1, len(keys)):
        var j = i
        while j > 0 and keys[j - 1] > keys[j]:
            keys.swap_elements(j - 1, j)
            matched.swap_elements(j - 1, j)
            j -= 1
    for important in [False, True]:
        for d in matched:
            if d.important == important and _accepted(d.name, d.value):
                props[d.name] = d.value
        for d in inline:
            if d.important == important and _accepted(d.name, d.value):
                props[d.name] = d.value
    return props^


struct _State(Copyable, Movable):
    """What an element receives from the elements around it."""

    var transform: Transform
    """From the element's own coordinates to the document's."""
    var opacity: Float64
    """The groups' opacities, multiplied."""
    var props: Dict[String, String]
    """The inherited properties, as written."""
    var ids: List[String]

    def __init__(out self):
        self.transform = Transform()
        self.opacity = 1.0
        self.props = Dict[String, String]()
        self.ids = List[String]()


def _fraction(text: String) raises -> Float64:
    """An opacity: a number or a percentage, clamped to 0…1."""
    var value = String(text.strip())
    var n: Float64
    if value.endswith("%"):
        n = atof(String(value[byte = : value.byte_length() - 1])) / 100.0
    else:
        n = atof(value)
    return min(max(n, 0.0), 1.0)


struct _Reader(Movable):
    """The walk over one document: its viewport, for percentages, and the
    parts found so far."""

    var parts: List[_DrawingPart]
    var gradients: Dict[String, XML]
    """Every gradient in the document, by its `id`."""
    var sheet: List[_CSSRule]
    """The rules of every `<style>` in the document, in order."""
    var viewport_width: Float64
    var viewport_height: Float64
    var to_create: Transform
    """From the document's coordinates to Create's: centred, y up."""

    def __init__(out self):
        self.parts = List[_DrawingPart]()
        self.gradients = Dict[String, XML]()
        self.sheet = List[_CSSRule]()
        self.viewport_width = 0.0
        self.viewport_height = 0.0
        self.to_create = Transform()

    def take(deinit self) -> List[_DrawingPart]:
        return self.parts^

    def length(
        self, element: XML, name: String, axis: Int, default: Float64 = 0.0
    ) raises -> Float64:
        """`element`'s length attribute `name`, as `length_text` reads it;
        `default` if it has none."""
        if not element.has_attribute(name):
            return default
        return self.length_text(element.string(name), axis)

    def length_text(self, text: String, axis: Int) raises -> Float64:
        """A length, a percentage measured across the viewport's width
        (`axis` 0), height (1), or diagonal (2)."""
        var value = String(text.strip())
        if value.endswith("%"):
            var n = atof(String(value[byte = : value.byte_length() - 1]))
            var across: Float64
            if axis == 0:
                across = self.viewport_width
            elif axis == 1:
                across = self.viewport_height
            else:
                across = sqrt(
                    (
                        self.viewport_width * self.viewport_width
                        + self.viewport_height * self.viewport_height
                    )
                    / 2.0
                )
            return n / 100.0 * across
        return _parse_length(value)

    def dash_lengths(self, text: String) raises -> List[Float64]:
        """A `stroke-dasharray`'s lengths, an odd list repeated to make it
        even, as SVG says; none for `none`, for lengths that are all 0, or
        for a negative one, which SVG reads as a solid stroke."""
        var value = String(text.strip())
        var lengths = List[Float64]()
        if value == "none" or value.byte_length() == 0:
            return lengths^
        var total = 0.0
        for piece in value.replace(",", " ").split():
            var n = self.length_text(String(piece), 2)
            if n < 0.0:
                return []
            total += n
            lengths.append(n)
        if total <= 0.0:
            return []
        if len(lengths) % 2 == 1:
            lengths.extend(lengths.copy())
        return lengths^

    def gradient(
        self, paint: String, box: Rectangle, state: _State, opacity: Float64
    ) raises -> Optional[_SVGGradient]:
        """The gradient a `url(#id)` paint names, for an element whose
        outline's box is `box` in its own coordinates; `None` if the paint
        isn't a `url`, names no gradient, or names one with no stops, or
        one in the element's box units when the box has no width or
        height, which SVG doesn't paint."""
        var id = _url(paint)
        if not id or id.value() not in self.gradients:
            return None
        # The gradient and those it takes its attributes and stops from.
        var chain = List[XML]()
        var at = self.gradients[id.value()]
        for _ in range(16):
            chain.append(at)
            var href = String()
            if at.has_attribute("href"):
                href = at.string("href")
            elif at.has_attribute("xlink:href"):
                href = at.string("xlink:href")
            if not href.startswith("#"):
                break
            var next = String(href[byte=1:])
            if next not in self.gradients:
                break
            at = self.gradients[next]
        var radial = _local_name(chain[0].name()) == "radialGradient"
        var units = _inherited(chain, "gradientUnits").or_else(
            "objectBoundingBox"
        )
        var in_box = units != "userSpaceOnUse"
        var to_space = Transform()
        if in_box:
            if box.width <= 0.0 or box.height <= 0.0:
                return None
            to_space = _matrix(
                box.width, 0, 0, box.height, box.left(), box.bottom()
            )
        var gradient_transform = _inherited(chain, "gradientTransform")
        if gradient_transform:
            to_space = to_space @ _parse_transform(gradient_transform.value())
        var stops = self.stops(chain, opacity)
        if len(stops) == 0:
            return None
        var start: Point
        var end = Point(0, 0)
        var radius = 0.0
        if radial:
            start = Point(
                self.coordinate(chain, "cx", "50%", 0, in_box),
                self.coordinate(chain, "cy", "50%", 1, in_box),
            )
            radius = self.coordinate(chain, "r", "50%", 2, in_box)
        else:
            start = Point(
                self.coordinate(chain, "x1", "0%", 0, in_box),
                self.coordinate(chain, "y1", "0%", 1, in_box),
            )
            end = Point(
                self.coordinate(chain, "x2", "100%", 0, in_box),
                self.coordinate(chain, "y2", "0%", 1, in_box),
            )
        return _SVGGradient(
            radial=radial,
            stops=stops^,
            start=start,
            end=end,
            radius=radius,
            to_world=self.to_create @ state.transform @ to_space,
        )

    def coordinate(
        self,
        chain: List[XML],
        name: String,
        default: String,
        axis: Int,
        in_box: Bool,
    ) raises -> Float64:
        """A gradient's coordinate: in the box's units, a fraction, where a
        percentage is of 1; in the user's, a length."""
        var text = String(_inherited(chain, name).or_else(default).strip())
        if in_box:
            if text.endswith("%"):
                return (
                    atof(String(text[byte = : text.byte_length() - 1])) / 100.0
                )
            return atof(text)
        return self.length_text(text, axis)

    def stops(
        self, chain: List[XML], opacity: Float64
    ) raises -> List[Tuple[Float64, Color]]:
        """The stops of the first gradient in `chain` that has any, each's
        opacity and `opacity` folded into its colour, each's offset no less
        than the one before."""
        var stops = List[Tuple[Float64, Color]]()
        for g in chain:
            var last = 0.0
            for child in g.children():
                if _local_name(child.name()) != "stop":
                    continue
                var offset = 0.0
                if child.has_attribute("offset"):
                    offset = _fraction(child.string("offset"))
                last = max(last, offset)
                var own = _declared(child, self.sheet)
                var color = _parse_color(
                    own.get("stop-color", "black"), Color.BLACK
                ).or_else(Color(0, 0, 0, 0))
                var stop_opacity = _fraction(own.get("stop-opacity", "1"))
                stops.append((last, _faded(color, stop_opacity * opacity)))
            if len(stops) > 0:
                break
        return stops^

    def walk(mut self, element: XML, state: _State) raises:
        """Read `element` and everything inside it. The root `<svg>` is
        read by `_read_svg`, so an `<svg>` here is nested: a group placed
        at its `x` and `y`, with its view box fitted to its `width` and
        `height` as its `preserveAspectRatio` says."""
        var name = _local_name(element.name())
        for skipped in materialize[_SKIPPED]():
            if name == skipped:
                return
        var inner = self.enter(element, state)
        if not inner:
            return
        if name == "svg" or name == "g" or name == "a" or name == "switch":
            var group = inner.take()
            if name != "svg":
                for child in element.children():
                    self.walk(child, group)
                return
            # Its size is 100% of the viewport around it unless it says.
            var width = self.length(element, "width", 0, self.viewport_width)
            var height = self.length(element, "height", 1, self.viewport_height)
            if width <= 0.0 or height <= 0.0:
                return  # SVG draws nothing in a viewport of no size
            group.transform = group.transform @ _matrix(
                1,
                0,
                0,
                1,
                self.length(element, "x", 0),
                self.length(element, "y", 1),
            )
            # Its own viewport, which percentages inside it measure: its
            # view box, or its size.
            var outer_width = self.viewport_width
            var outer_height = self.viewport_height
            self.viewport_width = width
            self.viewport_height = height
            if element.has_attribute("viewBox"):
                var box = _view_box(element.string("viewBox"))
                if box.width <= 0.0 or box.height <= 0.0:
                    self.viewport_width = outer_width
                    self.viewport_height = outer_height
                    return  # nor with a view box of no size
                group.transform = group.transform @ _fitted_view_box(
                    box,
                    width,
                    height,
                    _attribute(element, "preserveAspectRatio", "xMidYMid"),
                )
                self.viewport_width = box.width
                self.viewport_height = box.height
            for child in element.children():
                self.walk(child, group)
            self.viewport_width = outer_width
            self.viewport_height = outer_height
            return
        var subpaths = self.geometry(element, name)
        if len(subpaths) > 0:
            self.add(subpaths^, inner.value())

    def enter(self, element: XML, state: _State) raises -> Optional[_State]:
        """The state inside `element`: its properties, transform, opacity,
        and id over `state`'s; `None` if it isn't displayed."""
        var own = _declared(element, self.sheet)
        if own.get("display", "") == "none":
            return None
        var inner = state.copy()
        for entry in own.items():
            if not _is_inherited(entry.key):
                continue
            if entry.value == "inherit" or entry.value == "unset":
                continue  # the value around it, which `inner` has
            if entry.value == "initial":
                if entry.key in inner.props:
                    _ = inner.props.pop(entry.key)  # the default
                continue
            inner.props[entry.key] = entry.value
        if element.has_attribute("transform"):
            inner.transform = inner.transform @ _parse_transform(
                element.string("transform")
            )
        if element.has_attribute("id"):
            inner.ids.append(element.string("id"))
        if "opacity" in own:
            inner.opacity *= _fraction(own["opacity"])
        return inner^

    def geometry(self, element: XML, name: String) raises -> List[_Subpath]:
        """`element`'s outline as subpaths in its own coordinates; none for
        an element that isn't a shape, or a shape of no size, which SVG
        doesn't draw."""
        if name == "path":
            if not element.has_attribute("d"):
                return []
            return _parse_path_data(element.string("d"))
        var b = _PathBuilder()
        if name == "rect":
            var x = self.length(element, "x", 0)
            var y = self.length(element, "y", 1)
            var w = self.length(element, "width", 0)
            var h = self.length(element, "height", 1)
            if w <= 0.0 or h <= 0.0:
                return []
            var has_rx = element.has_attribute("rx")
            var has_ry = element.has_attribute("ry")
            var rx = self.length(element, "rx", 0)
            var ry = self.length(element, "ry", 1)
            if has_rx and not has_ry:
                ry = rx
            elif has_ry and not has_rx:
                rx = ry
            rx = min(max(rx, 0.0), w / 2.0)
            ry = min(max(ry, 0.0), h / 2.0)
            if rx == 0.0 or ry == 0.0:
                b.move_to(Point(x, y))
                b.line_to(Point(x + w, y))
                b.line_to(Point(x + w, y + h))
                b.line_to(Point(x, y + h))
            else:
                b.move_to(Point(x + rx, y))
                b.line_to(Point(x + w - rx, y))
                _arc_to(b, rx, ry, 0, False, True, Point(x + w, y + ry))
                b.line_to(Point(x + w, y + h - ry))
                _arc_to(b, rx, ry, 0, False, True, Point(x + w - rx, y + h))
                b.line_to(Point(x + rx, y + h))
                _arc_to(b, rx, ry, 0, False, True, Point(x, y + h - ry))
                b.line_to(Point(x, y + ry))
                _arc_to(b, rx, ry, 0, False, True, Point(x + rx, y))
            b.close()
        elif name == "circle" or name == "ellipse":
            var cx = self.length(element, "cx", 0)
            var cy = self.length(element, "cy", 1)
            var rx: Float64
            var ry: Float64
            if name == "circle":
                rx = self.length(element, "r", 2)
                ry = rx
            else:
                rx = self.length(element, "rx", 0)
                ry = self.length(element, "ry", 1)
            if rx <= 0.0 or ry <= 0.0:
                return []
            b.move_to(Point(cx + rx, cy))
            _arc_to(b, rx, ry, 0, False, True, Point(cx - rx, cy))
            _arc_to(b, rx, ry, 0, False, True, Point(cx + rx, cy))
            b.close()
        elif name == "line":
            b.move_to(
                Point(
                    self.length(element, "x1", 0), self.length(element, "y1", 1)
                )
            )
            b.line_to(
                Point(
                    self.length(element, "x2", 0), self.length(element, "y2", 1)
                )
            )
        elif name == "polyline" or name == "polygon":
            if not element.has_attribute("points"):
                return []
            var points = _parse_points(element.string("points"))
            if len(points) == 0:
                return []
            b.move_to(points[0])
            for i in range(1, len(points)):
                b.line_to(points[i])
            if name == "polygon":
                b.close()
        else:
            return []  # not a shape: an element SVG has or one it doesn't
        b.finish(False)
        return b^.take()

    def add(mut self, var subpaths: List[_Subpath], state: _State) raises:
        """A part for `subpaths`, painted as `state` says."""
        if state.props.get("visibility", "visible") != "visible":
            return
        # A move with no line after it draws nothing, and is left out, so
        # it doesn't widen the frame or a gradient's box.
        var drawn = List[_Subpath]()
        for subpath in subpaths:
            if len(subpath.path._outline.segments) > 0:
                drawn.append(subpath.copy())
        if len(drawn) == 0:
            return
        subpaths = drawn^
        var to_create = self.to_create @ state.transform
        var box = _bounds_of(subpaths)
        var any_open = False
        for ref subpath in subpaths:
            subpath.path = subpath.path._mapped(to_create)
            if not subpath.closed:
                any_open = True
        var rule = FillRule.NONZERO
        if state.props.get("fill-rule", "nonzero") == "evenodd":
            rule = FillRule.EVEN_ODD
        var shape = _filled(subpaths, rule)
        var current = _parse_color(
            state.props.get("color", "black"), Color.BLACK
        ).or_else(Color.BLACK)
        var fill_text = state.props.get("fill", "black")
        var fill_opacity = _fraction(state.props.get("fill-opacity", "1"))
        var fill_gradient = self.gradient(
            fill_text, box, state, fill_opacity * state.opacity
        )
        var fill: Optional[Color] = None
        if not fill_gradient:
            fill = _paint(fill_text, current, fill_opacity, state.opacity)
        var stroke_text = state.props.get("stroke", "none")
        var stroke_opacity = _fraction(state.props.get("stroke-opacity", "1"))
        var stroke = _paint(stroke_text, current, stroke_opacity, state.opacity)
        # A stroke can't take a gradient: it takes the gradient's middle
        # colour, unless the file gives a colour to fall back on.
        if _url(stroke_text) and not _fallback(stroke_text):
            var g = self.gradient(
                stroke_text, box, state, stroke_opacity * state.opacity
            )
            if g:
                stroke = g.value().solid()
        var width = 1.0
        if "stroke-width" in state.props:
            width = self.length_text(state.props["stroke-width"], 2)
        var scale = _scale_of(state.transform)
        width *= scale
        var cap = StrokeCap.FLAT
        var cap_text = state.props.get("stroke-linecap", "butt")
        if cap_text == "round":
            cap = StrokeCap.ROUND
        elif cap_text == "square":
            cap = StrokeCap.SQUARE
        var join = StrokeJoin.MITER
        var join_text = state.props.get("stroke-linejoin", "miter")
        if join_text == "round":
            join = StrokeJoin.ROUND
        elif join_text == "bevel":
            join = StrokeJoin.BEVEL
        var dash = self.dash_lengths(
            state.props.get("stroke-dasharray", "none")
        )
        for ref length in dash:
            length *= scale
        var dash_offset = 0.0
        if len(dash) > 0 and "stroke-dashoffset" in state.props:
            dash_offset = (
                self.length_text(state.props["stroke-dashoffset"], 2) * scale
            )
        var open = List[Path]()
        var closed = List[Shape]()
        if any_open:
            for subpath in subpaths:
                if subpath.closed:
                    closed.append(Shape(subpath.path))
                else:
                    open.append(subpath.path.copy())
        self.parts.append(
            _DrawingPart(
                shape^,
                open^,
                closed^,
                fill,
                fill_gradient^,
                stroke,
                width,
                cap,
                join,
                dash^,
                dash_offset,
                state.ids.copy(),
            )
        )


def _scale_of(t: Transform) -> Float64:
    """How much `t` scales a length, on average across directions: the
    square root of its area's scale."""
    return sqrt(abs(t._xx * t._yy - t._xy * t._yx))


def _inherited(chain: List[XML], name: String) raises -> Optional[String]:
    """Attribute `name` of the first gradient in `chain` that has it."""
    for g in chain:
        if g.has_attribute(name):
            return g.string(name)
    return None


def _url(text: String) -> Optional[String]:
    """The `id` a paint's `url(#id)` names, if it is one: not when a quote
    round it is never closed, which makes it a paint that can't be read."""
    var value = String(text.strip())
    if not value.startswith("url("):
        return None
    guard case .some(close) = value.find(")") else:
        return None
    var inside = String(String(value[byte=4:close]).strip())
    if inside.startswith("'") or inside.startswith('"'):
        var quote = String(inside[byte=0])
        if inside.byte_length() < 2 or not inside.endswith(quote):
            return None
        var unquoted = String(inside[byte = 1 : inside.byte_length() - 1])
        inside = unquoted^
    if inside.startswith("#"):
        var bare = String(inside[byte=1:])
        inside = bare^
    return inside^


def _fallback(text: String) -> String:
    """The colour written after a paint's `url(…)`, or nothing."""
    var value = String(text.strip())
    if not value.startswith("url("):
        return ""
    guard case .some(close) = value.find(")") else:
        return ""
    return String(String(value[byte = close + 1 :]).strip())


def _paint(
    text: String, current: Color, opacity: Float64, group_opacity: Float64
) raises -> Optional[Color]:
    """A `fill` or `stroke` as a colour, its opacity and the groups'
    folded into its alpha; `None` for `none`. A `url(…)` paint takes the
    colour written after it, or none: the caller looks for the gradient
    it names first."""
    var value = String(text.strip())
    if _url(value):
        value = _fallback(value)
        if value.byte_length() == 0:
            return None
    var color = _parse_color(value, current)
    if not color:
        return None
    return _faded(color.value(), opacity * group_opacity)


def _faded(c: Color, opacity: Float64) -> Color:
    var alpha = Float64(Int(c.alpha)) * opacity
    return c.with(alpha=UInt8(Int(alpha + 0.5)))


def _bounds_of(subpaths: List[_Subpath]) -> Rectangle:
    """The box round `subpaths`, in their own coordinates."""
    if len(subpaths) == 0:
        return Rectangle(Point(0, 0), 0, 0)
    var b = subpaths[0].path.bounds()
    var left = b.left()
    var right = b.right()
    var bottom = b.bottom()
    var top = b.top()
    for subpath in subpaths:
        var o = subpath.path.bounds()
        left = min(left, o.left())
        right = max(right, o.right())
        bottom = min(bottom, o.bottom())
        top = max(top, o.top())
    return Rectangle(
        Point((left + right) / 2.0, (bottom + top) / 2.0),
        right - left,
        top - bottom,
    )


comptime _MAX_DEPTH = 512
"""Deepest nesting a drawing takes, as `JSON`'s: the document is walked
recursively, so a deeper one raises rather than overflowing the stack."""


def _collect_gradients(
    element: XML, mut into: Dict[String, XML], depth: Int = 1
) raises:
    """Every gradient in or under `element`, by its `id`.

    Raises for an element nested deeper than `_MAX_DEPTH`, counting the
    root as 1. This walks the whole document before anything else does, so
    the walks after it needn't check."""
    if depth > _MAX_DEPTH:
        raise Error("elements nested deeper than ", _MAX_DEPTH, " levels")
    var name = _local_name(element.name())
    if (
        name == "linearGradient" or name == "radialGradient"
    ) and element.has_attribute("id"):
        into[element.string("id")] = element
    for child in element.children():
        _collect_gradients(child, into, depth + 1)


def _attribute(element: XML, name: String, default: String) raises -> String:
    """`element`'s attribute `name`, or `default` if it has none."""
    if element.has_attribute(name):
        return element.string(name)
    return default


def _fitted_view_box(
    box: Rectangle, width: Float64, height: Float64, aspect: String
) -> Transform:
    """From a view box's coordinates to those of the `width` by `height`
    viewport it is shown in, as `preserveAspectRatio` (`aspect`) fits it:
    stretched to fill it for `none`, and otherwise scaled evenly to fit
    inside it (`meet`, the default) or to cover it (`slice`), and aligned
    as `xMin`, `xMid`, or `xMax` and `YMin`, `YMid`, or `YMax` say."""
    var sx = width / box.width
    var sy = height / box.height
    var align = String("xMidYMid")
    var slice = False
    for piece in aspect.split():
        var word = String(piece)
        if word == "slice":
            slice = True
        elif word != "meet" and word != "defer":
            align = word^
    if align == "none":
        return _matrix(sx, 0, 0, sy, -box.left() * sx, -box.bottom() * sy)
    var s = max(sx, sy) if slice else min(sx, sy)
    var spare_x = width - box.width * s
    var spare_y = height - box.height * s
    var x = 0.0
    var y = 0.0
    if "xMid" in align:
        x = spare_x / 2.0
    elif "xMax" in align:
        x = spare_x
    if "YMid" in align:
        y = spare_y / 2.0
    elif "YMax" in align:
        y = spare_y
    return _matrix(s, 0, 0, s, x - box.left() * s, y - box.bottom() * s)


def _view_box(text: String) raises -> Rectangle:
    """A `viewBox`'s `min-x min-y width height`, as a rectangle in the
    document's coordinates, anchored at its top left."""
    var scanner = _Scanner(text, "viewBox")
    scanner.skip_spaces()
    var x = scanner.number()
    var y = scanner.number()
    var w = scanner.number()
    var h = scanner.number()
    if not scanner.at_end():
        raise scanner.fail("expected four numbers")
    return Rectangle(Point(x + w / 2.0, y + h / 2.0), w, h)


def _read_svg(root: XML) raises -> Tuple[List[_DrawingPart], Rectangle]:
    """The parts of the document `root` is the `<svg>` of, in Create's
    coordinates, and its frame there: the view box, centred on the
    origin."""
    var name = _local_name(root.name())
    if name != "svg":
        raise Error("the root element is <", root.name(), ">, not <svg>")
    var reader = _Reader()
    _collect_gradients(root, reader.gradients)  # checks the nesting too
    _collect_stylesheets(root, reader.sheet)
    var box: Optional[Rectangle] = None
    if root.has_attribute("viewBox"):
        box = _view_box(root.string("viewBox"))
    elif root.has_attribute("width") and root.has_attribute("height"):
        try:
            var w = _parse_length(root.string("width"))
            var h = _parse_length(root.string("height"))
            box = Rectangle(Point(w / 2.0, h / 2.0), w, h)
        except:
            pass  # a percentage: framed by what it holds, below
    var state = _State()
    reader.to_create = _matrix(1, 0, 0, -1, 0, 0)
    if box:
        var b = box.value()
        reader.viewport_width = b.width
        reader.viewport_height = b.height
        reader.to_create = _matrix(1, 0, 0, -1, -b.position.x, b.position.y)
    var inner = reader.enter(root, state)
    if inner:
        var group = inner.take()
        for child in root.children():
            reader.walk(child, group)
    var parts = reader^.take()
    if box:
        var b = box.value()
        return (parts^, Rectangle(Point(0, 0), b.width, b.height))
    # With no size given, the frame is what the parts cover, centred.
    return _centred(parts^)


def _edges(
    parts: List[_DrawingPart], *, painted_only: Bool
) -> Tuple[Float64, Float64, Float64, Float64]:
    """The left, bottom, right, and top of the box round the outlines of
    `parts`, or, with `painted_only`, of those that paint something; all 0
    for none."""
    var left = inf[DType.float64]()
    var bottom = left
    var right = -left
    var top = -left
    for part in parts:
        if painted_only and not part.paints():
            continue
        var boxes: List = [part.shape.bounds()]
        for path in part.open:
            boxes.append(path.bounds())
        for box in boxes:
            left = min(left, box.left())
            bottom = min(bottom, box.bottom())
            right = max(right, box.right())
            top = max(top, box.top())
    if left > right:
        return (0.0, 0.0, 0.0, 0.0)
    return (left, bottom, right, top)


def _centred(
    var parts: List[_DrawingPart],
) -> Tuple[List[_DrawingPart], Rectangle]:
    """`parts`, which were read with y flipped but not centred, moved so
    the box round them is centred on the origin, and that box."""
    if len(parts) == 0:
        return (parts^, Rectangle(Point(0, 0), 0, 0))
    var (left, bottom, right, top) = _edges(parts, painted_only=False)
    var shift = _matrix(
        1, 0, 0, 1, -(left + right) / 2.0, -(bottom + top) / 2.0
    )
    var moved = List[_DrawingPart](capacity=len(parts))
    for part in parts:
        moved.append(part.mapped(shift, 1.0))
    return (moved^, Rectangle(Point(0, 0), right - left, top - bottom))
