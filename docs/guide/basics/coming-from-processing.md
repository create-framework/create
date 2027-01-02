# Coming from Processing

Create is inspired by Processing, and much of it will feel familiar. This page lists what works
differently, and where to find the Create version of the calls you know.

## What will surprise you

These look like Processing but behave differently, and each one catches people out:

- **The origin is the centre of the screen, and y increases upwards.** `canvas.left()` and
  `canvas.bottom()` are negative, something falling moves towards negative y, and `rotate` turns
  counter-clockwise. See [Coordinates](coordinates.md#creates-coordinate-system).
- **Every shape is positioned by its centre**, rectangles and images included, as if
  `rectMode(CENTER)` and `imageMode(CENTER)` were always on.
- **Shapes are not filled by default.** A shape drawn with no style is a thin outline; call
  `canvas.fill(...)` to fill it. See [Style](../drawing/style.md#defaults).
- **A sketch starts in a colour scheme, light unless set.** Every frame is cleared to the scheme's
  background, and the stroke, the text, and the fill (once switched on) take the scheme's colours,
  so a sketch with no colours of its own turns dark with
  `canvas.set_color_scheme(ColorScheme.dark())` or `--dark`. See
  [Style](../drawing/style.md#colours-by-role).
- **`fill` doesn't colour text.** Text has its own colour, `canvas.text_color(...)`.
- **A stroke sits inside the shape's edge** by default, not centred on it, so a stroked shape is
  exactly as big as its numbers say. `canvas.stroke_alignment(StrokeAlign.CENTER)` gives
  Processing's look. See [Strokes](../drawing/strokes.md).
- **Every frame starts from the style `__init__` left, and from no transform.** A `fill` set in
  `__init__` lasts, as one set in `setup` does, but one set in `update` lasts only until the end of
  its frame, where in Processing it would carry into the next `draw`. There is nothing to push and
  pop between frames; within a frame, a `with` block limits a change to the code inside it. See
  [What lasts how long](programs.md#what-lasts-how-long).
- **A sketch without `draw()` is a program without `update`.** What `__init__` draws stays on
  screen, and is drawn again when the window changes size. There is no `noLoop()` to call. See
  [Still pictures](programs.md#still-pictures).
- **There are no event callbacks** such as `keyPressed()` or `mousePressed()`. `update` asks the
  devices instead, every frame. See [Input](../interaction/input.md).
- **`just_` means "this frame".** Processing's `mousePressed` variable, true while the button is
  held, is `app.input.is_pressed(Mouse.LEFT)`. `app.input.just_pressed(Mouse.LEFT)` is true only in
  the frame the button goes down, like the moment `mousePressed()` would be called.
- **Escape doesn't quit.** It is an ordinary key, free for a pause menu or for leaving a text field.
  To quit on it, bind it to the built-in action: `app.input.bind(Action.QUIT, Key.ESCAPE)`. F11
  switches full screen in every program. See [Built-in
  actions](../interaction/actions.md#built-in-actions).
- **Fading trails need the autoclear off.** Every frame starts cleared, so a translucent
  `background()` blends over a clean frame, not over the last one. Call `canvas.disable_autoclear()`
  in `__init__` to keep the previous frame's drawing. See [The
  background](../drawing/canvas.md#the-background).
- **Time is in seconds.** Move things by `app.time.delta`, the seconds since the last frame, rather
  than by a fixed step per frame, so they move at the same speed at any frame rate. See
  [Time](../motion/time.md).
- **State lives in fields.** A program is a struct; what Processing keeps in global variables is a
  field of it, given its starting value in `__init__`, which is the struct's constructor and does
  `setup()`'s job. See [Programs](programs.md#parameters-and-fields).
- **The sketch's globals are on `app`.** What Processing makes global in every sketch, such as
  `frameCount`, `mouseX`, and `keyPressed`, is on the `app` that `__init__` and `update` are handed,
  in three groups: `app.time`, `app.input`, and `app.window`. So `frameCount` is
  `app.time.frame_count()`, and `keyPressed()` with `keyCode == UP` is
  `app.input.just_pressed(Key.UP)`. Drawing is on the `canvas` beside it.

## Where things are

### The program

| Processing | Create |
|---|---|
| `setup()` | `__init__(...)` |
| `draw()` | `update(...)` |
| `size(w, h)` | `run[P]("Title", width=w, height=h)`, the [design size](coordinates.md#design-size-and-autoscale) |
| `fullScreen()` | `run[P](..., mode=WindowMode.FULLSCREEN)` |
| `width`, `height` | `canvas.width()`, `canvas.height()`, or the edges `canvas.left()` … `canvas.top()` |
| `frameCount` | `app.time.frame_count()` |
| `frameRate(30)`, `frameRate` | `app.time.set_max_frame_rate(30)`, `app.time.frame_rate()` |
| `millis()` | `app.time.elapsed`, in seconds |
| `exit()` | `app.window.close()` |
| `cursor(CROSS)`, `noCursor()` | `app.window.set_cursor(Cursor.CROSSHAIR)`, `app.window.set_cursor(Cursor.HIDDEN)` |

### Drawing and style

| Processing | Create |
|---|---|
| `rect(x, y, w, h)`, `ellipse(...)`, `line(...)` | `canvas.rectangle((x, y), w, h)`, `canvas.ellipse(...)`, `canvas.line(...)`, all [centred](../drawing/canvas.md#shapes) |
| `point(x, y)` | `canvas.point((x, y))`, a dot as wide as the stroke is thick, round unless the cap is `SQUARE` |
| `beginShape()`, `vertex`, `bezierVertex`, `quadraticVertex`, `endShape(CLOSE)` | `Path(start).line_to(…).bezier_to(…).quadratic_to(…).close()`, a `Shape` drawn with `canvas.draw(shape)` (see [Shape](../geometry/shapes.md#shape)) |
| `beginContour()` / `endContour()` | `shape.add(path)`, a closed path that cuts a hole (see [Holes and the fill rule](../geometry/shapes.md#holes-and-the-fill-rule)) |
| `endShape()` without `CLOSE` | `Path(start).line_to(…).bezier_to(…)`, left open: a curve, stroked with caps at both ends and never filled, drawn with `canvas.draw(path)` (see [Path](../geometry/curves.md#path)) |
| `background(c)` | `canvas.background(c)` |
| `fill(c)`, `noFill()` | `canvas.fill(c)`, `canvas.disable_fill()` |
| `stroke(c)`, `strokeWeight(w)`, `noStroke()` | `canvas.stroke(c, w)`, `canvas.disable_stroke()` |
| `strokeCap(ROUND)`, `strokeJoin(BEVEL)` | `canvas.stroke_cap(StrokeCap.ROUND)`, `canvas.stroke_join(StrokeJoin.BEVEL)` (see [Strokes](../drawing/strokes.md)) |
| `color(r, g, b)`, `colorMode(HSB)` | `Color(red, green, blue)`, `Color.hsv(hue, saturation, value)` (see [Colours](../drawing/colours.md)) |
| `lerpColor(a, b, t)` | `a.lerp(b, t)` |
| `red(c)`, `green(c)`, `blue(c)`, `alpha(c)` | `c.red`, `c.green`, `c.blue`, `c.alpha` |
| `translate(x, y)`, `rotate(a)`, `scale(s)` | `canvas.translate(Vector(x, y))`, `canvas.rotate(a)`, `canvas.scale(s)`, in the same order (see [Transforms](../math/transforms.md)) |
| `pushMatrix()` / `popMatrix()` | `with canvas.transform():` |
| `push()` / `pop()` for style | `with canvas.style(...):` |
| `textSize`, `textFont`, `textAlign` | `canvas.font_size`, `canvas.font`, `canvas.text_alignment` (see [Text](../drawing/text.md)) |
| `createFont`, `loadFont` | `Font.load(path)` |
| `tint(c)` | `canvas.tint(c)`, which multiplies every colour of a call, not only images |
| `saveFrame()`, `saveFrame("frame-####.png")` | `canvas.save_image()`, `canvas.save_image(numbered_path("frame.png"))`, or `save_screenshot` for the window's pixels (see [Saving images](../media/capture.md#saving-images) and [Naming the files](../media/capture.md#naming-the-files)) |
| `beginRecord(SVG, "frame.svg")` … `endRecord()` | `canvas.save_svg("frame.svg")`, once the frame is drawn (see [Saving an SVG](../media/capture.md#saving-an-svg)) |
| `get(x, y)` | `canvas.color_at(position)` (see [Reading the screen](../drawing/pixels.md#reading-the-screen)) |
| `createGraphics(w, h)` | `Canvas(w, h)` (see [Drawing into an image](../media/images.md#drawing-into-an-image)) |

### Input

| Processing | Create |
|---|---|
| `mouseX`, `mouseY` | `app.input.mouse_position`, measured from the centre, with y increasing upwards |
| `pmouseX`, `pmouseY` | `app.input.mouse_position - app.input.mouse_movement`, where it was last frame |
| `mousePressed` (variable) | `app.input.is_pressed(Mouse.LEFT)` |
| `mousePressed()` (callback) | `if app.input.just_pressed(Mouse.LEFT):` in `update` |
| `keyPressed()`, `keyCode` | `if app.input.just_pressed(Key.UP):` in `update` |
| `key` (the character typed) | `app.input.typed_text`, this frame's typed characters, with [text input enabled](../interaction/typing.md#enabling-text-input) |

### Maths, images, and data

| Processing | Create |
|---|---|
| `PVector` | `Point` for a position, `Vector` for a movement (see [Points and vectors](../math/points-and-vectors.md)) |
| `random(a, b)` | `random.float(a, b)`, on a `Random` field (see [Random numbers](../math/random-numbers.md)) |
| `PVector.random2D()` | `random.direction()`, a `Vector` of magnitude 1 (see [Lists and directions](../math/random-numbers.md#lists-and-directions)) |
| `v.mag()`, `v.setMag(m)`, `v.limit(m)` | `v.magnitude()`, `v.with_magnitude(m)`, `v.limit(m)`, each returning a new value |
| `IntList.shuffle()` | `random.shuffle(items)`, for a list of any type |
| `randomGaussian()` | `random.gaussian()`, or `random.gaussian(mean, deviation)` (see [Numbers that cluster](../math/random-numbers.md#numbers-that-cluster)) |
| `noise(x, y)` | `noise.at((x, y))`, on a `Noise` field (see [Noise](../math/noise.md)) |
| `map`, `lerp`, `constrain` | `map`, `lerp`, `clamp` (see [Interpolation](../math/interpolation.md)). `clamp` gives a `Float64` even for `int`s: `Int(clamp(i, 0, n - 1))` for an index |
| `floor(x)`, `ceil(x)` | `floor(x)`, `ceiling(x)`, which give a `Float64` rather than an `int`: `Int(floor(x))` for a whole number to index with (see [Maths functions](../math/interpolation.md#maths-functions)) |
| `float("3.5")`, `int("3")` | `Float64("3.5")`, `Int("3")`, which raise an error when the text isn't a number (see [Variables and numbers](mojo.md#variables-and-numbers)) |
| `atan2(y, x)` | `atan2(y, x)`, or `a.angle_to(b)` for the angle from one point to another (see [From a direction to an angle](../math/angles.md#from-a-direction-to-an-angle)) |
| `loadImage(path)` | `Image.load(path)` (see [Images](../media/images.md)) |
| `image(img, x, y)` | `canvas.image(img, (x, y))`, centred |
| `img.resize(w, h)`, `img.resize(w, 0)` | `img.resize(w, h)`, `img.resize(width=w)`, which return a resized copy (see [Drawing an image](../media/images.md#drawing-an-image)) |
| `noSmooth()`, for images | `canvas.image_scaling(ImageScaling.SHARP)` (see [Smooth or sharp](../media/images.md#smooth-or-sharp)) |
| `img.get(x, y, w, h)`, `img.copy()` with a region | `img.crop(x, y, w, h)`, counted from the top-left as Processing counts it (see [Cutting out part of an image](../media/images.md#cutting-out-part-of-an-image)) |
| `img.mask(other)`, `img.blend(src, ..., mode)` | `img.mask(other)`, which reads the mask's brightness and alpha, and `img.blend(other, mode, position=(x, y))`, centred if you leave `position` out (see [Masking and blending](../media/images.md#masking-and-blending)) |
| `img.loadPixels()`, `img.set(x, y, c)`, `img.updatePixels()` | `PixelBuffer(img)` to copy the pixels, `buffer.set_pixel(x, y, color)`, and `buffer.snapshot()` for an image of them (see [Building an image pixel by pixel](../drawing/pixels.md#building-an-image-pixel-by-pixel)) |
| `img.save(path)` | `img.save(path)`, PNG only (see [Saving an image](../media/images.md#saving-an-image)) |
| `loadTable`, `loadJSONObject` | `Table.load`, `JSON.load` (see [Tables](../data/tables.md) and [JSON](../data/json.md)) |
| `loadXML`, `getChild`, `getChildren`, `getInt`, `setString`, `addChild` | `XML.load`, `child`, `children`, `int`, `set`, `append` (see [XML](../data/xml.md)) |
| `loadStrings(path)`, `saveStrings(path, lines)` | `load_text(path).split("\n")`, `save_text(path, text)` (see [Files](../data/files.md)) |
| `listPaths(path)` | `list_folder(path)`, full paths in natural order |
| `sketchPath(path)`, `dataPath(path)` | `source_path(path)`, resolved against the calling source file (see [File paths](../data/files.md#file-paths)) |
| `SoundFile` (Sound library) | `Sound.load` and `Audio` (see [Audio](../media/audio.md)) |
| `SinOsc`, `SqrOsc`, `TriOsc`, `SawOsc`, `WhiteNoise`, `Env`, `LowPass` (Sound library) | `Oscillator`, `Envelope`, `Filter`, and `Synth` (see [Synthesis](../media/synthesis.md)) |
| `Amplitude`, `FFT`, `AudioIn` (Sound library) | `audio.level()`, `audio.spectrum()`, and `Microphone` (see [Sound analysis](../media/sound-analysis.md)) |
