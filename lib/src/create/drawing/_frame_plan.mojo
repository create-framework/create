"""How the GPU backend draws a batch: its blending and its use of the stencil,
as one value.

`GLRenderer` reads a frame's commands and says how the vertices that follow are
drawn by setting a `DrawState`; it is put into effect only when a batch is
drawn. So nothing here, or in the code that reads commands, calls a graphics
API, and two batches can be drawn as one exactly when their states are equal.
"""

from create.color.blend_mode import BlendMode

comptime PAINTED = 0x80
"""The stencil bit `StencilUse.PAINT_ONCE` marks a painted sample with: the
top of the 8 every target has, so the clip's levels keep the 7 below it."""


struct StencilUse(Equatable, ImplicitlyCopyable, Movable):
    """What a batch tests the stencil for and writes into it.

    One value for each use the renderer has, rather than a comparison, an
    operation, and masks that combine freely, so the uses are few and known.
    The batch's reference is the number a use compares with.
    """

    var value: Int

    comptime NONE = StencilUse(0)
    """Paints every sample, and leaves the stencil alone."""
    comptime INSIDE = StencilUse(1)
    """Paints the samples that hold the reference: a clip's depth."""
    comptime RAISE = StencilUse(2)
    """Paints nothing: adds 1 to the samples that hold the reference."""
    comptime LOWER = StencilUse(3)
    """Paints nothing: takes 1 from the samples that hold the reference."""
    comptime TAG = StencilUse(4)
    """Paints the samples that don't hold the reference yet, and gives it to
    them, so each is painted once."""
    comptime PAINT_ONCE = StencilUse(5)
    """Paints the samples that hold the reference, a clip's depth, and
    aren't marked, and marks them with `PAINTED`, so each is painted once."""
    comptime CLEAR = StencilUse(6)
    """Paints nothing: sets every sample to 0."""
    comptime CLEAR_MARKS = StencilUse(7)
    """Paints nothing: takes the `PAINTED` mark off every sample."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: StencilUse) -> Bool:
        return self.value == other.value

    def __ne__(self, other: StencilUse) -> Bool:
        return self.value != other.value

    def paints(self) -> Bool:
        """Whether the batch's colours reach the frame."""
        return (
            self == StencilUse.NONE
            or self == StencilUse.INSIDE
            or self == StencilUse.TAG
            or self == StencilUse.PAINT_ONCE
        )

    def leaves_values(self) -> Bool:
        """Whether the batch can leave a sample holding anything but 0 that
        a later `CLEAR` has to reach. `PAINT_ONCE`'s marks are taken off
        straight after it, so they don't count."""
        return (
            self == StencilUse.RAISE
            or self == StencilUse.LOWER
            or self == StencilUse.TAG
        )


struct DrawState(Equatable, ImplicitlyCopyable, Movable):
    """How a batch is drawn: how its colours combine with the frame's, and
    its use of the stencil. A new one blends `NORMAL` and has no use for the
    stencil."""

    var blend_mode: BlendMode
    var replaces: Bool
    """Whether the batch's colours replace the frame's, alpha included,
    rather than blend by `blend_mode`: a filter's."""
    var stencil: StencilUse

    def __init__(out self):
        self.blend_mode = BlendMode.NORMAL
        self.replaces = False
        self.stencil = StencilUse.NONE

    def __eq__(self, other: DrawState) -> Bool:
        return (
            self.blend_mode == other.blend_mode
            and self.replaces == other.replaces
            and self.stencil == other.stencil
        )

    def __ne__(self, other: DrawState) -> Bool:
        return not self == other

    def blended(self, mode: BlendMode) -> DrawState:
        """This state, blending by `mode`."""
        var out = self
        out.blend_mode = mode
        return out

    def replacing(self) -> DrawState:
        """This state, replacing the frame's colours."""
        var out = self
        out.replaces = True
        return out

    def using(self, stencil: StencilUse) -> DrawState:
        """This state, with `stencil` as its use of the stencil."""
        var out = self
        out.stencil = stencil
        return out
