"""A box of whole device pixels, which bounds the masks and layers built off
the device to what can reach the surface."""

from std.math import max, min


@fieldwise_init
struct PixelBox(Copyable, Equatable, ImplicitlyCopyable, Movable):
    """The pixels of columns `[x0, x1)` and rows `[y0, y1)`: none when either
    range is empty."""

    var x0: Int
    var y0: Int
    var x1: Int
    var y1: Int

    def width(self) -> Int:
        return max(self.x1 - self.x0, 0)

    def height(self) -> Int:
        return max(self.y1 - self.y0, 0)

    def is_empty(self) -> Bool:
        return self.x1 <= self.x0 or self.y1 <= self.y0

    def grown(self, dx: Int, dy: Int) -> Self:
        """This box with `dx` more columns on the left and on the right, and
        `dy` more rows above and below."""
        return Self(self.x0 - dx, self.y0 - dy, self.x1 + dx, self.y1 + dy)

    def moved(self, dx: Int, dy: Int) -> Self:
        return Self(self.x0 + dx, self.y0 + dy, self.x1 + dx, self.y1 + dy)

    def clipped(self, to: Self) -> Self:
        """The pixels in both boxes."""
        return Self(
            max(self.x0, to.x0),
            max(self.y0, to.y0),
            min(self.x1, to.x1),
            min(self.y1, to.y1),
        )

    def contains(self, other: Self) -> Bool:
        """Whether every pixel of `other`, which isn't empty, is in this
        box."""
        return (
            self.x0 <= other.x0
            and self.y0 <= other.y0
            and self.x1 >= other.x1
            and self.y1 >= other.y1
        )
