"""The picture of a program without an `update`: what its `__init__` drew,
kept as commands, so that it can be drawn again at any size.

See `Program.update` in `create/app/program.mojo`, whose default keeps one.
"""

from create.math.transform import Transform

from ._clip import _Clip
from ._command import (
    ClearPayload,
    FilterPayload,
    ImagePayload,
    RenderCommand,
)
from ._command_buffer import CommandBuffer
from ._resources import Resources
from ._shape_command import flatten_again


struct _StillPicture(Movable):
    """Frame 1's commands and clips, and the mapping they were recorded
    under."""

    var commands: List[RenderCommand]
    var clips: List[_Clip]
    var base_inv: Transform
    """The window pixels to screen mapping of the frame it was drawn in."""

    def __init__(out self, buffer: CommandBuffer, base_inv: Transform):
        """Keep what `buffer` holds. Taken before the letterbox is recorded,
        which each frame records for its own size."""
        self.commands = buffer.commands.copy()
        self.clips = buffer.clips.copy()
        self.base_inv = base_inv

    def record(
        self,
        mut buffer: CommandBuffer,
        base: Transform,
        base_inv: Transform,
        screen_w: Float64,
        screen_h: Float64,
        scale: Float64,
    ):
        """Put the picture in `buffer` in place of what it holds, mapped to
        the window by `base`, whose inverse is `base_inv`, on a screen of
        `screen_w` by `screen_h` units at `scale` pixels each.

        A command's geometry is local, and everything a replay needs follows
        from its transform, so moving the transform to the new mapping draws
        the picture afresh at the new size, rather than stretching pixels.
        Two things were settled for the old size, and are worked out again:
        the polygon a curved shape was flattened to, and the area a gradient,
        image, or shader background, or a filter, spans.
        """
        buffer.commands = self.commands.copy()
        buffer.clips = self.clips.copy()
        buffer.autoclear_head = False
        buffer.recorded += 1
        for ref command in buffer.commands:
            if command.payload.isa[FilterPayload]():
                command.payload = FilterPayload(screen_w, screen_h)
            elif (
                command.payload.isa[ClearPayload]()
                and command.paint.fill_source
            ):
                command.payload = ClearPayload(screen_w, screen_h)
        # Left alone at the same size, so rounding can't move an edge.
        if base_inv == self.base_inv:
            return
        var remap = base @ self.base_inv
        for ref command in buffer.commands:
            command.transform = remap @ command.transform
            flatten_again(command, Transform(), scale)
        for ref clip in buffer.clips:
            clip.region.transform = remap @ clip.region.transform
            flatten_again(clip.region, Transform(), scale)

    def keep_images(self, mut resources: Resources):
        """Count the picture's images as used, so that they don't expire."""
        for command in self.commands:
            if command.payload.isa[ImagePayload]():
                resources.keep_image(command.payload[ImagePayload].image)
            var fill = command.paint._fill_image()
            if fill:
                resources.keep_image(fill.value().id)
