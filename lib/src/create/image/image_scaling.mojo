struct ImageScaling(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How an image looks when it is shown larger than its own size.

    - `SMOOTH` blends each pixel into the ones beside it, so a photo or a
      painting stays soft rather than turning into blocks. Images are smooth
      unless told otherwise.
    - `SHARP` shows each of the image's pixels as a block with hard edges,
      which is how pixel art is meant to look.

    ```mojo
    # In `__init__`, for a game drawn in pixel art:
    canvas.image_scaling(ImageScaling.SHARP)

    # In `update`, for one image:
    canvas.image(self.hero, (0, 0), 128, 128, scaling=ImageScaling.SHARP)
    ```

    Set it with `canvas.image_scaling` or the `image_scaling` keyword of
    `canvas.style`/`Style`, and every image drawn after it follows it: with
    `canvas.image`, as a fill, as a `Pattern`'s tiles, and in the shadow an
    image casts. `canvas.image`, `Image.resize`, and `Image.mask` take it as
    `scaling` too, for one image alone.

    It changes only an image shown larger than its size, whether by the width
    and height it is given, the transform, the camera, or a display with more
    than one pixel to the unit. Made smaller, an image looks the same under
    both. `SHARP` blocks are all the same size only when the image is enlarged
    a whole number of times, such as 2 or 3: at 1.5 times, some are a pixel
    wider than others.
    """

    var value: Int

    comptime SMOOTH = ImageScaling(0)
    # blended into the pixels beside it
    comptime SHARP = ImageScaling(1)
    # a block with hard edges

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: ImageScaling) -> Bool:
        return self.value == other.value

    def __ne__(self, other: ImageScaling) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == ImageScaling.SMOOTH:
            writer.write("ImageScaling.SMOOTH")
        elif self == ImageScaling.SHARP:
            writer.write("ImageScaling.SHARP")
        else:
            writer.write("ImageScaling(", self.value, ")")
