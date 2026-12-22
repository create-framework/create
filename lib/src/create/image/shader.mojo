from create.color.color import Color
from .pixel import Pixel


trait Shader(Copyable, Deinitable, Movable):
    """A program's own effect, worked out one pixel at a time: a struct
    whose `color` method gives the colour of each pixel it shades.

    ```mojo
    from create import *


    @fieldwise_init
    struct Ripple(Shader):
        var time: Float64
        var center: Point

        def color(self, pixel: Pixel) -> Color:
            var d = pixel.position.distance(self.center)
            var offset = sin(d / 8 - self.time * 4) * 3
            return pixel.sample(pixel.position + Vector(offset, offset))
    ```

    A shader is used in three places:

    - **On an image:** `image.filter(shader)` gives a new image, each of
      its pixels the shader's colour for the pixel of `image` under it.
    - **As a fill:** `canvas.fill(shader)`, `Style(fill=shader)`, and
      `canvas.background(shader)` paint a shape, or the whole background,
      with it, as a `Gradient` does.
    - **Over what is drawn:** `canvas.filter(shader)` shades everything
      drawn so far on the canvas.

    **Its settings are its fields.** Build a new value whenever they change,
    such as every frame for a shader that moves with time:
    `canvas.filter(Ripple(app.time.elapsed, app.input.mouse_position))`.
    The canvas keeps a copy of the value when it is drawn with, so two
    shapes drawn with different settings each keep their own.

    **`color` takes `self` read only,** since the canvas shades many pixels
    at once on several threads. It has to give a pixel's colour from the
    shader's fields and the `Pixel` alone, the same colour every time.
    """

    def color(self, pixel: Pixel) -> Color:
        """The colour of `pixel`, which `Pixel` describes."""
        ...
