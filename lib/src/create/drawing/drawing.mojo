"""`Drawing`: vector art loaded from an SVG file."""

from std.collections import Set
from std.memory import ArcPointer

from create._native import Slot, address, check, entry, layout_of
from create._path import _caller_relative
from create.data import XML
from create.geometry import Rectangle, Shape
from create.math import Number, Point, Transform, Vector
from .canvas import Canvas
from .drawable import Drawable
from ._svg import _DrawingPart, _edges, _read_svg


comptime _ReadDrawing = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_drawing_load` and `create_drawing_parse`: the address of the
resolved path or of the text, of the `Optional[Drawing]` to read into, the
program's `_DRAWING_LAYOUT`, and the address of the error `String`;
`False`, having written the error, if the file can't be read, the text
doesn't parse, or the layouts differ."""

comptime _DRAWING_LAYOUT = layout_of[Drawing, _DrawingPart]()
"""The sizes of `Drawing` and of its parts, as one number: the program
passes it to the library, which refuses a value laid out differently from
its own."""


struct Drawing(Copyable, Drawable, Movable):
    """Vector art loaded from an SVG file: shapes, each with its own fill
    and stroke, drawn as a whole, sharp at any size. `load`, `parse`,
    `width`, `height`, `bounds`, `shapes`, `ids`, `has_id`, `trimmed`,
    `contains`, `move_to`, `move_by`, `rotate`, `scale`.

    Every vector editor (Inkscape, Illustrator, Figma, Affinity) saves SVG,
    so a logo, an icon, or a level's outline drawn in one loads as it was
    drawn:

    ```mojo
    # In `__init__`, building the `logo` and `map` fields:
    var logo = Drawing.load("logo.svg")
    var map = Drawing.load("europe.svg")

    # In `update`:
    canvas.draw(self.logo, (0, 0), width=300)  # 300 units wide, sharp
    for country in self.map.shapes():
        if country.contains(app.input.mouse_position):
            with canvas.style(fill=Color.YELLOW):
                canvas.draw(country)
    var france = self.map["france"]  # by the element's id
    ```

    **A drawing is centred on the origin.** The file's view box, the
    rectangle its editor framed it in, lands centred on `(0, 0)` with y
    pointing up, one SVG unit to one unit, as an image is centred where it
    is drawn. `canvas.draw(drawing)` draws it there at its own size, in the
    current transform.

    **Each shape keeps the style the file gives it**: its fill and stroke,
    and how they are drawn. The canvas's opacity, tint,
    blend mode, and shadow still apply to the whole drawing. Groups are
    read through: their transforms and opacity are applied to the shapes
    inside them, so `shapes()` is every shape in drawing order.

    It reads the shapes (`path`, `rect`, `circle`, `ellipse`, `line`,
    `polyline`, `polygon`), groups, nested `svg`s, transforms, fill and
    stroke colours and opacities, stroke thickness, caps, joins, and dashes,
    fill rules, linear and radial gradients, and a `<style>` sheet's rules
    by element, class, and `id`. It leaves out text, images, filters, masks,
    clip paths, markers, `use`, and anything else, without a word, as a
    browser leaves out what it doesn't know. The user guide's "Drawings"
    page says how each is read.

    A drawing is an asset: it never changes, and `move_to`, `move_by`,
    `rotate`, and `scale` give a new one. Copying one shares its shapes, so
    it costs nothing. Not printable.
    """

    var _parts: ArcPointer[List[_DrawingPart]]
    var _frame: Rectangle

    def __init__(
        out self,
        *,
        var _parts: List[_DrawingPart],
        _frame: Rectangle,
    ):
        self._parts = ArcPointer(_parts^)
        self._frame = _frame

    def __init__(out self, *, copy: Self):
        self._parts = copy._parts
        self._frame = copy._frame

    # Loading.

    @staticmethod
    @always_inline
    def load(path: String) raises -> Self:
        """Load an SVG file. A file that can't be read, isn't XML, or holds
        something that isn't SVG, such as a path's data that doesn't parse,
        raises, naming the file. So does one whose elements are nested more
        than 512 deep.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        # The path is resolved here, where the program's line is known; the
        # library reads and parses the file, which a program would
        # otherwise compile.
        var resolved = _caller_relative(path)
        var drawing = Slot(Optional[Drawing]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadDrawing, "create_drawing_load"]()(
                address(resolved),
                drawing.address(),
                _DRAWING_LAYOUT,
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("Drawing.load: ", e)
        var loaded = drawing^.take()
        return loaded.take()

    @staticmethod
    @always_inline
    def parse(text: String) raises -> Self:
        """Read SVG text already in memory, as `load` reads a file."""
        var drawing = Slot(Optional[Drawing]())
        var error = Slot(String())
        try:
            var ok = entry[_ReadDrawing, "create_drawing_parse"]()(
                address(text),
                drawing.address(),
                _DRAWING_LAYOUT,
                error.address(),
            )
            check(ok, error^)
        except e:
            raise Error("Drawing.parse: ", e)
        var parsed = drawing^.take()
        return parsed.take()

    @staticmethod
    def _load(path: String) raises -> Drawing:
        """`load`, from a path already resolved: the library's half."""
        var root = XML._load(path)
        try:
            return Drawing._from(root)
        except e:
            raise Error(path, ": ", e)

    @staticmethod
    def _parse_here(text: String) raises -> Drawing:
        """`parse`, without the call's subject: the library's half."""
        return Drawing._from(XML._parse_here(text))

    @staticmethod
    def _from(root: XML) raises -> Drawing:
        var read = _read_svg(root)
        return Drawing(_parts=read[0].copy(), _frame=read[1])

    # Drawing.

    def draw(self, mut canvas: Canvas):
        """Draw every shape, in the order the file has them, each in its
        own style over the canvas's."""
        for part in self._parts[]:
            part.draw(canvas)

    # What it is.

    def width(self) -> Float64:
        """The width of its frame, the file's view box, in units."""
        return self._frame.width

    def height(self) -> Float64:
        """The height of its frame, the file's view box, in units."""
        return self._frame.height

    def bounds(self) -> Rectangle:
        """The smallest upright rectangle round its frame, the file's view
        box, which is centred on the origin until the drawing is moved.
        Shapes the file draws outside its view box reach outside it."""
        return self._frame.bounds()

    def center(self) -> Point:
        """The centre of its frame: the origin until it is moved."""
        return self._frame.position

    def shapes(self) -> List[Shape]:
        """Every shape, in drawing order, each closed: an open line's
        shape is the area it would enclose if closed. Draw one with
        `canvas.draw(shape)` in a style of your own, or test it with
        `contains`."""
        var shapes = List[Shape](capacity=len(self._parts[]))
        for part in self._parts[]:
            shapes.append(part.shape.copy())
        return shapes^

    def contains(self, point: Point) -> Bool:
        """Whether any of its shapes holds `point`, by the shape's fill
        rule, whether the shape is filled or not."""
        for part in self._parts[]:
            if part.shape.contains(point):
                return True
        return False

    def __getitem__(self, id: String) raises -> Drawing:
        """The part of it the element with the `id` holds: that shape, or
        every shape in that group, in the same frame, so it draws where it
        does in the whole drawing. Its `bounds` are therefore the whole
        drawing's; `trimmed` frames it by its own shapes. Raises if no
        element has the `id`, which `has_id` tests.

        ```mojo
        # In `update`, with a `cards: Drawing` field: one card, drawn where
        # it sits in the file, then on its own, 80 units wide.
        canvas.draw(self.cards["ace"])
        canvas.draw(self.cards["ace"].trimmed(), (0, 0), width=80)
        ```
        """
        var parts = List[_DrawingPart]()
        for part in self._parts[]:
            for part_id in part.ids:
                if part_id == id:
                    parts.append(part.copy())
                    break
        if len(parts) == 0:
            raise Error("Drawing.__getitem__: no element has the id '", id, "'")
        return Drawing(_parts=parts^, _frame=self._frame)

    def trimmed(self) -> Self:
        """It framed by its own shapes: `bounds`, `width`, `height`, and
        `center` are then those of the smallest upright box round them,
        rather than the file's view box. This one is unchanged.

        Use it on a part, `drawing["id"]`, to place or size the part alone.
        The shapes stay where they are, so `canvas.draw(part)` draws it in
        the same place either way, while `canvas.draw(part, position)`
        centres what is drawn on `position`.

        The box is round the shapes' outlines, so a stroke reaches past it by
        half its thickness, as a shape's does. A shape with neither a fill
        nor a stroke isn't counted. A drawing in which no shape paints keeps
        its frame."""
        for part in self._parts[]:
            if part.paints():
                var (left, bottom, right, top) = _edges(
                    self._parts[], painted_only=True
                )
                var trimmed = self.copy()
                trimmed._frame = Rectangle(
                    Point((left + right) / 2, (bottom + top) / 2),
                    right - left,
                    top - bottom,
                )
                return trimmed^
        return self.copy()

    def ids(self) -> List[String]:
        """The `id` of every element that holds a shape, each once, in the
        order the file has them, a group's before those inside it. Each can
        be given to `drawing[id]`."""
        var ids = List[String]()
        var seen = Set[String]()
        for part in self._parts[]:
            for id in part.ids:
                if id not in seen:
                    seen.add(id)
                    ids.append(id)
        return ids^

    def has_id(self, id: String) -> Bool:
        """Whether an element with the `id` holds a shape, so that
        `drawing[id]` gives a part rather than raising."""
        for part in self._parts[]:
            if id in part.ids:
                return True
        return False

    # Moving: each a new drawing.

    def move_to(self, position: Point) -> Self:
        """It moved so its frame's centre is at `position`; this one is
        unchanged."""
        return self.move_by(position - self._frame.position)

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        return self._mapped(
            Transform(translation=delta), 1.0, self._frame.move_by(delta)
        )

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`;
        this one is unchanged."""
        var around = Vector(about)
        return self._mapped(
            Transform(
                translation=around - around.rotate(angle), rotation=angle
            ),
            1.0,
            self._frame.rotate(angle, about=about),
        )

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`, its strokes' thickness
        with it; this one is unchanged. A factor below 0 scales as 0."""
        var f = max(Float64(factor), 0.0)
        return self._mapped(
            Transform(translation=Vector(about) * (1.0 - f), scale=f),
            f,
            self._frame.scale(f, about=about),
        )

    def _mapped(self, t: Transform, factor: Float64, frame: Rectangle) -> Self:
        """Its parts mapped by `t`, which scales lengths by `factor`, in
        `frame`."""
        var parts = List[_DrawingPart](capacity=len(self._parts[]))
        for part in self._parts[]:
            parts.append(part.mapped(t, factor))
        return Drawing(_parts=parts^, _frame=frame)
