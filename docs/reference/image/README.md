# create.image

Images: `Image` and `PixelBuffer`, and `Shader` and `Pixel`, a program's own per-pixel effects.

## Types

| Type | Description |
|---|---|
| [`Image`](image.md) | An RGBA image, row-major, 8 bits per channel: an asset, never changed once made. |
| [`PixelBuffer`](pixelbuffer.md) | Pixels to change one at a time, and to show as an `Image`. |
| [`Pixel`](pixel.md) | One pixel a `Shader` shades: where it is, and what it is drawn over. |

## Traits

| Trait | Description |
|---|---|
| [`Shader`](shader.md) | A program's own effect, worked out one pixel at a time: a struct whose `color` method gives the colour of each pixel it shades. |
