# create.image

Images: `Image`, `PixelBuffer`, and `ImageScaling`, and `Shader` and `Pixel`, a program's own per-pixel effects.

## Types

| Type | Description |
|---|---|
| [`Image`](image.md) | A picture, loaded from a file or made by the program, and drawn with `canvas.image`: an asset, never changed once made. Each of its pixels is a `Color`, and copying an image is cheap, since copies share their pixels. |
| [`ImageScaling`](imagescaling.md) | How an image looks when it is shown larger than its own size. |
| [`PixelBuffer`](pixelbuffer.md) | Pixels to change one at a time, and to show as an `Image`. |
| [`Pixel`](pixel.md) | One pixel a `Shader` shades: where it is, and what it is drawn over. |

## Traits

| Trait | Description |
|---|---|
| [`Shader`](shader.md) | A program's own effect, worked out one pixel at a time: a struct whose `color` method gives the colour of each pixel it shades. |
