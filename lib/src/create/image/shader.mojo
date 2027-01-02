from std.iter import downcast
from std.reflection import reflect
from std.traits import is_trivially_copyable

from create.color.color import Color, Color32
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

        def color(self, pixel: Pixel) -> Color32:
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

    **A fill, a background, or a filter over the canvas runs on the graphics
    card** when the card draws the frames and can run Mojo;
    `app.window.shader_backend()` says whether it can. Tiny shapes and
    `image.filter` run on the CPU. The shader is written the same way for both.

    **Use only 32-bit types in it:** `Float32`, `Point32`, `Vector32`, and
    `Color32`, and `Noise32` for noise. A shader calculates in `Float32`, the precision graphics cards
    work in, so a `Pixel` holds these types too. The maths functions, such as
    `sin`, give a `Float32` for a `Float32`. Given a `Float64`, or a number
    written out on its own, they don't compile for a graphics card.

    **Its settings are its fields.** Build a new value whenever they change,
    such as every frame for a shader that moves with time:
    `canvas.filter(Ripple(Float32(app.time.elapsed), (0, 0)))`, which rounds
    the time, a `Float64`, to a `Float32`.
    The canvas keeps a copy of the value when it is drawn with, so two
    shapes drawn with different settings each keep their own.

    **Its fields are plain values:** numbers, `Bool`s, `Color32`s,
    `Point32`s, `Vector32`s, `Noise32`s, and structs, `Array`s, or `Optional`s of them. A
    `List`, a `String`, or an `Image` holds its contents elsewhere in memory,
    where a graphics card couldn't read them, so a shader with such a field
    doesn't compile. Nor does one with a `Float64`, a `Point`, a `Vector`, a
    `Noise`, or a `Color`: `Color32(color)` makes a `Color32` from a `Color`. To read an
    image, filter it, and call `pixel.sample`.

    **`color` takes `self` read only,** since the canvas shades many pixels
    at once. It has to give a pixel's colour from the
    shader's fields and the `Pixel` alone, the same colour every time.
    """

    def color(self, pixel: Pixel) -> Color32:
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
                " Color32, but `"
            ),
            name,
            "` isn't one",
        )
        comptime if _is_plain[types[i]]():
            comptime assert not _holds_float64[types[i]](), String(
                "a shader calculates in Float32, but `",
                name,
                (
                    "` holds or calculates in Float64: make it a Float32, a"
                    " Point32, a Vector32, a Color32, or a Noise32"
                ),
            )


def _is_plain[T: AnyType]() -> Bool:
    """Whether a `T` is made only of numbers and `Bool`s: one of them, or a
    struct, an `Array`, or an `Optional` of them. A type that is none of these,
    such as a `Pointer` or a `Tuple`, isn't plain, even if copying it copies its
    bytes and nothing else."""
    comptime if not _copies_bytes[T]():
        return False
    elif _is_number[T]():
        return True
    elif _is_container[T]():
        return _is_plain[_Element[T]]()
    else:
        comptime type = reflect[T]
        comptime if not type.is_struct() or type.base_name() == "Tuple":
            return False
        else:
            comptime fields = type.field_types()
            comptime for i in range(type.field_count()):
                comptime if not _is_plain[fields[i]]():
                    return False
            return True


def _holds_float64[T: AnyType]() -> Bool:
    """Whether `T`, which is plain, is a `Float64` or a `Color`, or holds one.
    A `Color` holds only bytes, but it calculates in `Float64`."""
    comptime if _is_container[T]():
        return _holds_float64[_Element[T]]()
    elif _is_number[T]():
        return "DType.float64" in reflect[T].name()
    elif reflect[T].name() == reflect[Color].name():
        return True
    else:
        comptime type = reflect[T]
        comptime fields = type.field_types()
        comptime for i in range(type.field_count()):
            comptime if _holds_float64[fields[i]]():
                return True
        return False


def _copies_bytes[T: AnyType]() -> Bool:
    """Whether copying a `T` copies its bytes and nothing else."""
    return is_trivially_copyable[T]


def _is_number[T: AnyType]() -> Bool:
    """Whether `T` is a `Bool` or a number, each of which is a `SIMD`."""
    comptime name = reflect[T].name()
    return name == "Bool" or name.startswith("SIMD[")


def _is_container[T: AnyType]() -> Bool:
    """Whether `T` is an `Array` or an `Optional`, whose fields don't show what
    type it holds."""
    comptime name = reflect[T].name()
    return conforms_to(T, Iterable) and (
        name.startswith("std.collections.array.Array[")
        or name.startswith("std.collections.optional.Optional[")
    )


comptime _Element[T: AnyType] = downcast[T, Iterable].IteratorType[
    ImmStaticOrigin
].Element
"""What the container `T` holds, which iterating over it gives."""
