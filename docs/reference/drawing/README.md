# create.drawing

Drawing: `Canvas`, `Drawable`, `Drawing` (vector art from an SVG file), `Text`, `Style`, and the type of its `fill=` keyword (`OptionalFill`), `Gradient` and its `GradientStop`, `Pattern`, `Camera`, and the settings that shape a frame (`Antialiasing`, `Autoscale`, `StrokeCap`, `StrokeJoin`, `StrokeDash`, `StrokeAlign`, `RenderBackend`), and how a capture's file is named (`FileNaming`).

## Types

| Type | Description |
|---|---|
| [`RenderBackend`](renderbackend.md) | Which renderer draws a run's frames: `run`'s and `run_headless`'s `backend`. |
| [`Antialiasing`](antialiasing.md) | How smoothly the edges of shapes are drawn. |
| [`StrokeAlign`](strokealign.md) | Where a region's stroke sits against the shape's edge. |
| [`StrokeCap`](strokecap.md) | How the two open ends of a stroked line or curve are finished. |
| [`StrokeJoin`](strokejoin.md) | How a stroke turns a corner. |
| [`StrokeDash`](strokedash.md) | How a stroke is broken into dashes along its length. |
| [`FileNaming`](filenaming.md) | How a capture's file is named from the path it is given. |
| [`Autoscale`](autoscale.md) | How the program's design size maps onto the window. |
| [`Gradient`](gradient.md) | A smooth run of colours across a shape's fill, or across the background. |
| [`GradientStop`](gradientstop.md) | A colour placed at a position along a `Gradient`, from 0 at its start to 1 at its end. |
| [`Pattern`](pattern.md) | An image repeated across a shape's fill, or across the background: a brick wall, a wooden floor, a hatching. |
| [`Style`](style.md) | A set of style changes: how something is painted, independent of where it goes. Each part is optional, and a part left unset changes nothing. |
| [`OptionalFill`](optionalfill.md) | A fill that may be left out: a `Color`, a `ColorRole` that the colour scheme turns into a colour, a `Gradient`, a `Pattern`, an `Image`, a `Shader`, or `None`. |
| [`Camera`](camera.md) | What part of world space maps onto the screen. |
| [`Canvas`](canvas.md) | One frame: the geometry and the rendering API. |
| [`Text`](text.md) | A piece of text placed in the world, to draw with `canvas.draw`. |
| [`Drawing`](drawing.md) | Vector art loaded from an SVG file: shapes, each with its own fill and stroke, drawn as a whole, sharp at any size. `load`, `parse`, `width`, `height`, `bounds`, `shapes`, `contains`, `move_to`, `move_by`, `rotate`, `scale`. |

## Traits

| Trait | Description |
|---|---|
| [`Drawable`](drawable.md) | Something drawn onto a canvas through `canvas.draw`: a program's own type, made of the shapes and curves it draws. |
