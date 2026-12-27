"""How the GPU backend draws a frame, as values: a batch's blending and its use
of the stencil (`DrawState`), the pixels a texture is given (`TextureUpload`),
the draw calls (`Draw`), and the parts of a frame they make up (`Segment`).

`FramePlanner` makes them from a frame's commands, and `GPURenderer` carries them
out. The planner names each texture by an id of its own, and only the renderer
knows the texture behind it. So nothing here, or in the planner, calls a graphics
API, and two batches can be drawn as one exactly when their states are equal.
"""

from std.memory import ArcPointer

from create.color.blend_mode import BlendMode
from create.color.color import Color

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


struct TextureFormat(Equatable, ImplicitlyCopyable, Movable):
    """What a texture's texels hold, and how the shader reads them."""

    var value: Int

    comptime RGBA = TextureFormat(0)
    """Four bytes: red, green, blue, and alpha."""
    comptime ALPHA = TextureFormat(1)
    """One byte, read as alpha: a mask on an image slot."""
    comptime RED = TextureFormat(2)
    """One byte, read as red: the glyph atlas."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: TextureFormat) -> Bool:
        return self.value == other.value

    def __ne__(self, other: TextureFormat) -> Bool:
        return self.value != other.value

    def channels(self) -> Int:
        """The bytes a texel takes."""
        return 4 if self == TextureFormat.RGBA else 1


comptime ATLAS_TEXTURE = 0
"""The id of the glyph atlas's texture."""
comptime RAMP_TEXTURE = 1
"""The id of the gradient ramps' texture."""
comptime FIRST_TEXTURE = 2
"""The id of the first texture made after those two. Ids count up and are never
used again, so one never names another texture later."""


struct TextureUpload(Movable):
    """Pixels to put in a texture: a new texture's, or a part of one there
    is."""

    var texture: Int
    """The texture's id."""
    var creates: Bool
    """Whether the texture is made, `width` x `height`, to hold the pixels.
    Otherwise it exists, and they replace a part of it."""
    var format: TextureFormat
    var smooth: Bool
    """Whether a new texture is read bilinearly, rather than by its nearest
    texel."""
    var x: Int
    var y: Int
    """Where the pixels' top-left one goes in the texture."""
    var width: Int
    var height: Int
    var pixels: ArcPointer[List[UInt8]]
    """The rows from the top, without a gap between them. Shared, so an
    image's own pixels aren't copied."""

    @staticmethod
    def create(
        texture: Int,
        width: Int,
        height: Int,
        var pixels: ArcPointer[List[UInt8]],
        format: TextureFormat,
        smooth: Bool,
    ) -> TextureUpload:
        """A new texture's pixels."""
        return TextureUpload(
            texture, True, format, smooth, 0, 0, width, height, pixels^
        )

    @staticmethod
    def replace(
        texture: Int,
        x: Int,
        y: Int,
        width: Int,
        height: Int,
        var pixels: List[UInt8],
        format: TextureFormat,
    ) -> TextureUpload:
        """The pixels for a part of a texture of `format` there is already."""
        return TextureUpload(
            texture,
            False,
            format,
            False,
            x,
            y,
            width,
            height,
            ArcPointer(pixels^),
        )

    def __init__(
        out self,
        texture: Int,
        creates: Bool,
        format: TextureFormat,
        smooth: Bool,
        x: Int,
        y: Int,
        width: Int,
        height: Int,
        var pixels: ArcPointer[List[UInt8]],
    ):
        debug_assert(
            len(pixels[]) == width * height * format.channels(),
            "a texture's pixels don't fill it: ",
            len(pixels[]),
            " bytes for ",
            width,
            " x ",
            height,
        )
        self.texture = texture
        self.creates = creates
        self.format = format
        self.smooth = smooth
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.pixels = pixels^


struct Draw(Copyable, Movable):
    """One draw call: a run of its segment's triangles, and all it takes to
    draw them."""

    var first_index: Int
    var index_count: Int
    """The run in `Segment.indices`: three a triangle."""
    var state: DrawState
    var reference: Int
    """What `state`'s use of the stencil compares with."""
    var images: List[Int]
    """The id of the texture on each image slot the draw samples, in slot
    order."""

    def __init__(
        out self,
        first_index: Int,
        index_count: Int,
        state: DrawState,
        reference: Int,
        var images: List[Int],
    ):
        self.first_index = first_index
        self.index_count = index_count
        self.state = state
        self.reference = reference
        self.images = images^


struct Segment(Movable):
    """A part of a frame: uploads, then a clear if there is one, then draws,
    each in order. No upload replaces a texel that a draw of its own segment
    reads as it was before."""

    var uploads: List[TextureUpload]
    var clear_color: Optional[Color]
    """The opaque colour the frame is cleared to before the draws, or `None`
    to draw over what it holds."""
    var draws: List[Draw]
    var vertices: List[Float32]
    var indices: List[UInt32]
    """The draws' triangles, as `VertexBuffer` lays them out."""

    def __init__(out self):
        self.uploads = List[TextureUpload]()
        self.clear_color = None
        self.draws = List[Draw]()
        self.vertices = List[Float32]()
        self.indices = List[UInt32]()
