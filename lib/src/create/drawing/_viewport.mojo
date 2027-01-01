from std.math import min
from create.math.transform import Transform
from create.math.vector import Vector
from create.math.point import Point
from .autoscale import Autoscale


struct Viewport(Copyable, ImplicitlyCopyable, Movable):
    """The design-space mapping: how world coordinates land on the framebuffer.

    One home for the geometry `Canvas` reports and renders through, so the two
    cannot drift. Owns no window and no pixels: it is pure arithmetic over a
    framebuffer size, which is what makes it unit-testable on its own.
    """

    var width: Float64
    var height: Float64
    var autoscale: Autoscale
    var scale: Float64
    var pixel_w: Int
    var pixel_h: Int
    var offset_x: Float64
    var offset_y: Float64
    var _design_w: Float64
    var _design_h: Float64

    def __init__(out self):
        self.width = 0.0
        self.height = 0.0
        self.autoscale = Autoscale.OFF
        self.scale = 1.0
        self.pixel_w = 0
        self.pixel_h = 0
        self.offset_x = 0.0
        self.offset_y = 0.0
        self._design_w = 0.0
        self._design_h = 0.0

    def set_design(mut self, width: Float64, height: Float64):
        """Set the design size, the space the program is authored in.

        Stores only: the caller recomputes the mapping with `set_size`, so a
        design change and a resize go through the same path.
        """
        self._design_w = width
        self._design_h = height

    def set_size(
        mut self,
        pixel_w: Int,
        pixel_h: Int,
        logical: Optional[Tuple[Float64, Float64]] = None,
    ):
        """Recompute the design-space mapping for a framebuffer of this size,
        stretched over a window `logical` pixels in size: the framebuffer's
        own size when not given.

        With autoscale on, the program keeps the size it was authored
        in and the content is scaled to fit inside the window, so a
        sketch built for 1280x720 looks the same on any screen. Both modes
        derive the same uniform factor and differ only in what happens to the
        window area the design does not cover: `FIT` centres the design and
        leaves letterbox bars, `EXTEND` anchors it at the origin and grows the
        design size to fill the frame, so the leftover becomes extra world.
        With autoscale off, a unit is one of the window's logical pixels,
        so `width`/`height` are the logical size whatever the framebuffer's,
        and the layout is the same at any density.
        """
        self.pixel_w = pixel_w
        self.pixel_h = pixel_h
        if (
            self.autoscale != Autoscale.OFF
            and self._design_w > 0.0
            and self._design_h > 0.0
        ):
            self.scale = min(
                Float64(pixel_w) / self._design_w,
                Float64(pixel_h) / self._design_h,
            )
            if self.autoscale == Autoscale.EXTEND:
                # The axis that constrained the scale divides back out to its
                # design size; the other one gains the slack as world space.
                # Not rounded: the extent is the window's, which a whole
                # number of units would miss by up to half of one.
                self.width = Float64(pixel_w) / self.scale
                self.height = Float64(pixel_h) / self.scale
                self.offset_x = 0.0
                self.offset_y = 0.0
            else:
                self.width = self._design_w
                self.height = self._design_h
                self.offset_x = (
                    Float64(pixel_w) - self._design_w * self.scale
                ) / 2.0
                self.offset_y = (
                    Float64(pixel_h) - self._design_h * self.scale
                ) / 2.0
        else:
            var size = logical.or_else((Float64(pixel_w), Float64(pixel_h)))
            self.width = size[0]
            self.height = size[1]
            self.scale = Float64(pixel_w) / size[0]
            self.offset_x = 0.0
            self.offset_y = 0.0

    def scaled(self) -> Bool:
        """Whether the design maps onto the framebuffer as anything but 1:1."""
        return self.scale != 1.0 or self.offset_x != 0.0 or self.offset_y != 0.0

    def has_bars(self) -> Bool:
        """Whether the letterbox applies: under `EXTEND` the design covers the
        whole framebuffer, and at 1:1 there is nothing left over."""
        return self.scaled() and self.autoscale != Autoscale.EXTEND

    def content(self) -> Tuple[Int, Int, Int, Int]:
        """The framebuffer's pixels inside the letterbox bars, as the edges
        `(x0, y0, x1, y1)` of `[x0, x1) x [y0, y1)`: all of them when it has
        no bars. The far edges round to the nearest pixel, so a bar can cover
        the pixel the design's last row or column ends in."""
        if not self.has_bars():
            return (0, 0, self.pixel_w, self.pixel_h)
        return (
            Int(self.offset_x),
            Int(self.offset_y),
            Int(self.offset_x + self.width * self.scale + 0.5),
            Int(self.offset_y + self.height * self.scale + 0.5),
        )

    def left(self) -> Float64:
        """Screen x of the left edge: negative, since the origin is centred."""
        return -self.width / 2.0

    def right(self) -> Float64:
        return self.width / 2.0

    def bottom(self) -> Float64:
        """Screen y of the bottom edge: negative, since y grows upward."""
        return -self.height / 2.0

    def top(self) -> Float64:
        return self.height / 2.0

    def base_matrix(self) -> Transform:
        """The screen-to-pixel mapping: origin centred, y up.

        Anchoring on the framebuffer centre covers all three autoscale modes
        at once: `offset_x + scale * width / 2` equals `pixel_w / 2` for
        `OFF`, `FIT`, and `EXTEND` alike.

        Screen space, not world space: this knows nothing of `Camera`, which
        sits between the two and is `Canvas`'s concern, not `Viewport`'s.
        """
        return Transform(
            translation=Vector(
                Float64(self.pixel_w) / 2.0, Float64(self.pixel_h) / 2.0
            )
        ) @ Transform(scale_x=self.scale, scale_y=-self.scale)

    def pixel_to_screen(self, pixel: Point) -> Point:
        """Map a window pixel position into screen space.

        The inverse of `base_matrix`, done in arithmetic: pointer positions
        reach the program in the same space
        `canvas.left`/`right`/`bottom`/`top` describe. Camera-independent, like
        the rest of `Viewport`: a program using a `Camera` converts on top
        with `Camera.to_world`.
        """
        return Point(
            (pixel.x - Float64(self.pixel_w) / 2.0) / self.scale,
            (Float64(self.pixel_h) / 2.0 - pixel.y) / self.scale,
        )
