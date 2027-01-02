# Capture

A program can save what it draws: a single frame as a PNG image or an SVG drawing, to share or
print, or a stretch of frames as an animated GIF. This page explains all three. Reading the colours
of what has been drawn from inside the program is in
[Pixels](../drawing/pixels.md#reading-the-screen), and making images of your own in
[Images](images.md).

## Saving images

Two calls save the frame as a PNG. **Each saves what has been drawn before it**, at the moment it is
called, as the code reads from top to bottom. So save at the end of `update` to have the whole
frame:

```mojo
# At the end of `update`: S saves the frame at twice the design size, as image-0001.png, …
if app.input.just_pressed(Key.S):
    canvas.save_image(pixel_scale=2.0)
```

Saving earlier leaves out what is drawn after it, which is a way to choose what goes in the file,
such as the scene without the score drawn over it:

```mojo
# In `update`, with a `draw_scene` method and a `score` field: P saves the scene without the score.
self.draw_scene(canvas)
if app.input.just_pressed(Key.P):
    canvas.save_image("scene.png")
canvas.text("Score: " + String(self.score), (0, canvas.top() - 20))
```

- **`canvas.save_image(path, pixel_scale=1.0, transparent=False)`** saves what the program drew: the
  design size times `pixel_scale`, without the letterbox bars. It comes out the same on every
  machine and on both backends, so it is the one for artwork, posters, and tests. `transparent=True`
  leaves the background out, so wherever nothing was drawn is transparent.
- **`canvas.save_screenshot(path)`** saves what the user saw: the frame's own pixels, letterbox bars
  included, at the window's [pixel density](../basics/coordinates.md#pixel-density). It depends on
  the window's size and the machine, so it is the one for a bug report or sharing a running sketch.

- **Both are drawn on the CPU**, from what the program drew, whichever backend draws the window. So
  a screenshot on the GPU backend matches the screen apart from the smoothed edges of shapes.
- **With the autoclear off**, a save starts from the picture earlier frames left on the screen, as
  the frame itself does (see [The canvas](../drawing/canvas.md#the-background)).

Every call saves a file, so a frame can be saved more than once, such as a preview and a print at a
larger `pixel_scale`. On an offscreen canvas both save what it has drawn so far too, its own pixels
as they are unless `save_image` is given a `pixel_scale` (see [Drawing into an
image](images.md#drawing-into-an-image)). To save an image the program made, such as a generated
texture, without drawing it, use `image.save(path)` (see [Saving an
image](images.md#saving-an-image)).

### Saving an SVG

**`canvas.save_svg(path, transparent=False)`** saves the frame as an SVG file. A PNG holds pixels,
which blur or turn blocky when they are enlarged. An SVG describes the shapes themselves, so it
stays sharp at any size, and a drawing program such as Inkscape or Illustrator can edit each shape:

```mojo
# At the end of `update`: V saves the frame as an SVG.
if app.input.just_pressed(Key.V):
    canvas.save_svg("poster.svg")
```

Choose an SVG for a logo, a large print, a laser cutter or a pen plotter, or a drawing to carry on
with by hand. Choose a PNG for a picture made of pixels, such as a photo with a filter over it, and
for sharing where SVGs aren't accepted.

- **Shapes and curves stay shapes and curves**, with their gradients, patterns, strokes, dashes,
  outer shadows, and clips.
- **Text is written as the outlines of its letters.** It looks the same on a computer without the
  font, but a drawing program can't edit its words.
- **An image is stored in the file as its own pixels**, once, however often it is drawn.
- **What an SVG can't describe is stored as an image**, at two pixels to the unit, in its place
  among the shapes: a fill by a [shader](../drawing/shaders.md), an inset shadow, and a few strokes,
  such as a dashed one inside the edge of a polygon.
- **A filter, `BlendMode.ADD`, and `BlendMode.SUBTRACT` flatten what is under them.** They work on
  the pixels already drawn, so everything drawn up to there becomes one image. What is drawn
  afterwards is written as shapes again.

**Only this frame's shapes are in the file**, so draw the whole picture in the frame that saves it.
With the autoclear off, what earlier frames left on the screen is stored as an image underneath.

`transparent=True` leaves the background out, as `save_image`'s does. There is no `pixel_scale`,
since an SVG has no pixels: the file is the design size, and is enlarged where it is used.

**For a pen plotter**, draw lines only. A plotter follows each path with its pen and ignores fills,
so switch them off with `canvas.disable_fill()`, and leave out the background with
`transparent=True`.

### Saving part of the screen

**A rectangle before the path saves only what is inside it**, such as one panel, or the play area
without the score beside it. The rectangle is in screen space, as `snapshot`'s is (see
[Pixels](../drawing/pixels.md#reading-the-screen)), and the file is the rectangle's size times
`pixel_scale`:

```mojo
# In `update`, once the frame is drawn: P saves the left half of the screen at twice its size.
if app.input.just_pressed(Key.P):
    var left_half = Rectangle(
        (canvas.left(), 0), canvas.width() / 2, canvas.height(), anchor=Anchor.LEFT
    )
    canvas.save_image(left_half, "left-half.png", pixel_scale=2.0)
```

Everything else about `save_image` holds for a part of the screen too. The rectangle must be
upright, and cover at least one pixel at that `pixel_scale`; otherwise the program stops. Where the
rectangle reaches past the edge of the screen, the frame has nothing, so the file is transparent
there with `transparent=True`, and black without it.

`save_svg` takes a rectangle in the same way, `canvas.save_svg(left_half, "left-half.svg")`. The
file is transparent past the edge of the screen either way.

### When a save fails

**Saving can fail**, such as when the disk is full, or the program may not write there. The file is
then left as it was: a save writes a temporary file first, and replaces the old one only once the
new one is complete. The call raises an error. Catch it with `try` to tell the player and carry on,
rather than end the program (see [Errors](../basics/mojo.md#errors)):

```mojo
# At the end of `update`, with a `message: String` field drawn on the screen:
if app.input.just_pressed(Key.S):
    try:
        canvas.save_image("out/picture.png")
        self.message = "Saved"
    except e:
        self.message = String("Not saved: ", e)
```

## Naming the files

**Without a path, every capture gets a file of its own.** `save_image()` saves `image-0001.png`,
then `image-0002.png`, and so on, `save_svg()` saves `image-0001.svg` and onwards,
`save_screenshot()` saves `screenshot-0001.png` and onwards, and `start_recording()` saves
`recording-0001.gif` and onwards. The files go beside the source file that makes the call, as every
path does (see [File paths](../data/files.md#file-paths)). The first capture of a run looks for the
highest number already in the folder and carries on from there, so a new run never replaces what an
earlier one saved.

**With a path, the file is saved there**, replacing a file already there, so
`save_image("poster.png")` always leaves one `poster.png`, the latest. Any folders in the path that
don't exist yet are created. The path must end as its kind of file does, in `.png`, `.svg`, or
`.gif`; otherwise the program stops.

**To number a path of your own, pass it through `numbered_path`**, which adds the next number before
the extension. It works for every file a program saves, not only captures (see [Numbering
files](../data/files.md#numbering-files)):

```mojo
# In `update`: P saves posters/poster-0001.png, posters/poster-0002.png, …
if app.input.just_pressed(Key.P):
    canvas.save_image(numbered_path("posters/poster.png"))
```

**A capture without a path doesn't say which name its file got.** When the program needs the name,
such as to show it, call `numbered_path` first and keep what it returns:

```mojo
# In `update`, with a `message: String` field drawn on the screen:
if app.input.just_pressed(Key.I):
    var path = numbered_path("image.png")
    canvas.save_image(path)
    self.message = "Saved " + path
```

**Saving every frame** makes a sequence of images to turn into a video. The numbers count up one a
frame, which is what a video tool such as [ffmpeg](https://ffmpeg.org/) reads:

```mojo
# At the end of `update`: frames/frame-0001.png, frames/frame-0002.png, …
canvas.save_image(numbered_path("frames/frame.png"))
```

```bash
ffmpeg -framerate 60 -i frames/frame-%04d.png -pix_fmt yuv420p video.mp4
```

Saving a PNG every frame is slow, so the program runs slower than usual while it saves. Motion that
moves by `app.time.delta` then moves further each frame, and the video plays faster than the program
looked.

## Recording

`canvas.start_recording(path, seconds=, frames=, fps=30, pixel_scale=1.0, dither=False,
transparent=False)` records an animated GIF, starting with the frame it is called in. GIF is the
only format, so the path must end in `.gif`. Without a path, it records `recording-0001.gif`,
`recording-0002.gif`, and so on (see [Naming the files](#naming-the-files)):

```mojo
# In `update`: R records the next five seconds.
if app.input.just_pressed(Key.R):
    canvas.start_recording("capture.gif", seconds=5)
```

See [lib/examples/capture](../../../lib/examples/capture/main.mojo).

- **Each frame is a `save_image`:** the design size times `pixel_scale`, without the letterbox bars,
  drawn on the CPU. So both backends and every machine record exactly the same file, and a headless
  run records the same file every time. The one exception is below.
- **With the autoclear off, it keeps what the screen keeps.** Each recorded frame holds the drawing
  of every frame since recording started, including the frames between two captured ones, because
  every frame is drawn into the recording while it runs. That means every frame is drawn a second
  time, on the CPU.

  It starts from the picture already on screen: the recording's first frame is the window's own
  pixels, scaled to the recording's size, so that one frame depends on the window and the backend.
  Whatever starts the screen's picture over, such as resizing the window or, on the GPU, changing
  the antialiasing, starts the recording's over too.
- **It lasts across frames**, like the [canvas
  settings](../drawing/canvas.md#settings-that-outlive-the-frame), until one of these ends it and
  saves the file:
  - `seconds` of the run's time have passed, or `frames` frames have been recorded;
  - `canvas.stop_recording()` is called, and the file is complete when it returns;
  - the run ends.

  `canvas.cancel_recording()` ends it without saving. `canvas.is_recording()` is whether a recording
  is running, and starting a new one finishes the one in progress first.
- **It is written to a separate file first**, the file's name with a few random characters and
  `.partial` added, which replaces the file only when the recording finishes. So a file already
  there survives a cancelled recording, and a crash leaves a `.partial` file, which is safe to
  delete, rather than a broken GIF. Each recording has a separate file of its own, so when two
  programs record to the same path at once, it ends up as one of the two recordings, whole.
- **A recording that fails to write stops.** Its frames are written while the program goes on, so a
  failure there, such as a full disk, can't raise from a call of the program's. The recording ends
  instead, its `.partial` file is deleted, and `canvas.is_recording()` is false. The next
  `start_recording`, `stop_recording`, or `cancel_recording` raises the error rather than doing
  anything else, so a `try` around it reports it. If none is called, the error is raised when the
  run ends.

  A recording can also end by itself, at its `seconds` or `frames`. To know whether it was saved,
  call `stop_recording` once `is_recording` turns false: with nothing to stop, it only raises the
  failure, if there was one:

  ```mojo
  # At the end of `update`, with a `was_recording: Bool` field and a `message: String` one:
  if self.was_recording and not canvas.is_recording():
      try:
          canvas.stop_recording()
          self.message = "Recording saved"
      except e:
          self.message = String("Recording not saved: ", e)
  self.was_recording = canvas.is_recording()
  ```
- **A rectangle before the path records only what is inside it**, as `save_image`'s does (see
  [Saving part of the screen](#saving-part-of-the-screen)). It is the rectangle the call gives for
  the whole recording, so it doesn't follow anything that moves. A smaller area also makes recording
  cheaper:

  ```mojo
  # In `update`, with a `panel: Rectangle` field: R records the panel for three seconds.
  if app.input.just_pressed(Key.R):
      canvas.start_recording(self.panel, "panel.gif", seconds=3)
  ```
- **It keeps to the run's clock:** it captures a frame `fps` times a second of the run's time (at
  most 50). On a display faster than that, some frames are skipped, and a frame that took long to
  draw is shown for longer in the GIF, so the GIF plays at the speed the program ran.
- **`transparent=True` leaves the background out**, as `save_image`'s does: clears and
  `background()` calls are dropped, and each frame replaces the last rather than drawing over it. A
  GIF's pixels can only be fully transparent or fully opaque, so a pixel less than half opaque is
  left out and the rest are drawn fully opaque. Smoothed edges therefore come out hard, though in
  their own colour, with no fringe. With the autoclear off, a transparent recording starts from
  nothing rather than the screen, whose picture has the background in it.
- **Only what changed is stored:** each frame after the first holds only the rectangle that changed
  since the one before. A frame where nothing changed isn't stored at all; the one before is shown
  for longer instead. So a mostly still scene makes a small file. A transparent recording stores
  every frame whole.
- **A palette per frame:** a GIF frame holds at most 256 colours. A frame with no more than that is
  stored exactly; one with more is reduced to the 256 that best represent it. `dither=True` hides
  the bands that reduction leaves in smooth gradients by scattering pixels of nearby colours, at the
  cost of a grainy look. Each recorded frame is drawn a second time, on the CPU, so recording a
  scene that is slow to draw slows it down further. The GIF is made from those frames on a thread of
  its own, beside the program. The program waits for it when frames come faster than it can store
  them, as large dithered ones can. It also waits when the recording finishes, while the last few
  frames are stored, which can hold up that one frame.
- `start_recording` raises if it can't open the output file, and `stop_recording` if it can't finish
  it, which deletes the unfinished file. Recording on an offscreen canvas, giving a path without the
  `.gif` ending, giving both `seconds` and `frames`, or a rectangle that is turned or covers less
  than a pixel stops the program. Each of `seconds`, `frames`, `fps`, and `pixel_scale` must be more
  than 0, and `fps` must be at most 50.
