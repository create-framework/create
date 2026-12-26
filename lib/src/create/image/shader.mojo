from std.reflection import reflect

from create.color.color import Color
from .pixel import Pixel


trait Shader(Copyable, Deinitable, Movable):
    """A program's own effect, worked out one pixel at a time: a struct
    whose `color` method gives the colour of each pixel it shades.

    ```mojo
    from create import *


    @fieldwise_init
    struct Ripple(Shader):
        var time: Float32
        var center: Point32

        def color(self, pixel: Pixel) -> Color:
            var d = pixel.position.distance(self.center)
            var offset = sin(d / 8 - self.time * 4) * 3
            return pixel.sample(pixel.position + Vector32(offset, offset))
    ```

    A shader is used in three places:

    - **On an image:** `image.filter(shader)` gives a new image, each of
      its pixels the shader's colour for the pixel of `image` under it.
    - **As a fill:** `canvas.fill(shader)`, `Style(fill=shader)`, and
      `canvas.background(shader)` paint a shape, or the whole background,
      with it, as a `Gradient` does.
    - **Over what is drawn:** `canvas.filter(shader)` shades everything
      drawn so far on the canvas.

    **It calculates in `Float32`,** the precision graphics cards work in:
    `position` and `local` are `Point32`s, a number field is a `Float32`, and
    a point or vector field is a `Point32` or `Vector32`. The maths functions,
    such as `sin`, give a `Float32` for a `Float32`.

    **Its settings are its fields.** Build a new value whenever they change,
    such as every frame for a shader that moves with time:
    `canvas.filter(Ripple(Float32(app.time.elapsed), (0, 0)))`, which rounds
    the time, a `Float64`, to a `Float32`.
    The canvas keeps a copy of the value when it is drawn with, so two
    shapes drawn with different settings each keep their own.

    **Its fields are plain values:** numbers, `Bool`s, `Color`s, `Point32`s,
    `Vector32`s, and structs or `Array`s of them. A `List`, a `String`, or an
    `Image` holds its contents elsewhere in memory, where a graphics card
    couldn't read them, so a shader with such a field doesn't compile. Nor
    does one with a `Float64`, a `Point`, or a `Vector`. To read an image,
    filter it, and call `pixel.sample`.

    **`color` takes `self` read only,** since the canvas shades many pixels
    at once on several threads. It has to give a pixel's colour from the
    shader's fields and the `Pixel` alone, the same colour every time.
    """

    def color(self, pixel: Pixel) -> Color:
        """The colour of `pixel`, which `Pixel` describes."""
        ...


def _check_fields[S: Shader]():
    """Refuses to compile a program whose shader `S` has a field that isn't a
    plain value or that holds a `Float64`. Called where a shader enters the
    library, so each is checked wherever it is used."""
    comptime shader = reflect[S]
    comptime names = shader.field_names()
    comptime types = shader.field_types()
    comptime for i in range(shader.field_count()):
        comptime name = names[i]
        comptime assert _is_plain[types[i]](), String(
            (
                "a shader's fields must be plain values, such as a Float32 or a"
                " Color, but `"
            ),
            name,
            "` isn't one",
        )
        comptime assert not _holds_float64[types[i]](), String(
            "a shader calculates in Float32, but `",
            name,
            "` holds a Float64: make it a Float32, a Point32, or a Vector32",
        )


def _is_plain[T: AnyType]() -> Bool:
    """Whether copying a `T` copies its bytes and nothing else, so that it
    holds nothing kept elsewhere."""
    comptime if conforms_to(T, Copyable):
        return T.__copy_ctor_is_trivial
    return False


def _holds_float64[T: AnyType]() -> Bool:
    """Whether `T` is a `Float64`, or a struct or an array with one in it."""
    comptime type = reflect[T]
    comptime if type.is_struct():
        # The name of a `Point`, or of an `Array` of `Float64`s, has the
        # precision in it.
        comptime if "DType.float64" in type.name():
            return True
        else:
            comptime fields = type.field_types()
            comptime for i in range(type.field_count()):
                comptime if _holds_float64[fields[i]]():
                    return True
    return False
