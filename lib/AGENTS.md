# AGENTS.md: the library

The library, Create itself. What applies to the whole repository is in the root
[AGENTS.md](../AGENTS.md) and [CONTRIBUTING.md](../CONTRIBUTING.md).

## Read always

These apply to every task in the library and are imported below:

- [CONTRIBUTING.md](CONTRIBUTING.md): a first change, and building, testing, and measuring the
  library.
- [ARCHITECTURE.md](ARCHITECTURE.md): the module layout, how a frame runs, the layering rules, and
  imports and public surface.
- From the user guide, [programs](../docs/guide/basics/programs.md),
  [coordinates](../docs/guide/basics/coordinates.md) and [points and
  vectors](../docs/guide/math/points-and-vectors.md): the shape of a program, the centred, y-up
  coordinates every other page assumes, and points and vectors, which the code conventions build on.

@CONTRIBUTING.md

@ARCHITECTURE.md

@../docs/guide/basics/programs.md

@../docs/guide/basics/coordinates.md

@../docs/guide/math/points-and-vectors.md

## Read when relevant

Each part of the library has a contributing guide of its own. Read the one for the part a task
touches; the `AGENTS.md` in its folder imports it, so it also loads when you work there:

| Read | When the task involves |
|---|---|
| [lib/src/CONTRIBUTING.md](src/CONTRIBUTING.md) | the library's code: its conventions for values, points and vectors, printing, failures and error messages, and Mojo |
| [docs/CONTRIBUTING.md](../docs/CONTRIBUTING.md) | the documentation site, the user guide, docstrings, and the generated API reference |
| [lib/examples/CONTRIBUTING.md](examples/CONTRIBUTING.md) | the examples or the project template |
| [lib/tests/README.md](tests/README.md) | writing or running tests, and how the GPU is covered |

The rest of the [user guide](../docs/guide/README.md) describes how the library behaves, which every
change must keep. Before changing, using, or answering questions about one of these areas, read its
page:

| Read | When the task involves |
|---|---|
| [mojo](../docs/guide/basics/mojo.md) | the Mojo a program needs, explained for newcomers: numbers, `mut`, structs and their `__init__` (`out self`, setting every field), `@fieldwise_init`, `Optional`, `raises`/`try`, `^`, `ref` |
| [coming from processing](../docs/guide/basics/coming-from-processing.md) | how Create differs from Processing, or a Processing call's equivalent |
| [the canvas](../docs/guide/drawing/canvas.md) | `canvas.draw` and the shape calls, `Drawable`, the background and autoclear, `clear`, transforms and guards, antialiasing, clipping |
| [style](../docs/guide/drawing/style.md) | `Style` as a set of changes and `over`, the defaults, fill and stroke switches, `canvas.style(...)`, corner radius as style, colours by role (`ColorRole`, `canvas.set_color_scheme`), tint, opacity, blend modes |
| [colours](../docs/guide/drawing/colours.md) | `Color`: channels and alpha, named colours, hex, HSV, OKLCH, `lerp`, `luminance` |
| [strokes](../docs/guide/drawing/strokes.md) | stroke thickness, `StrokeAlign`, `StrokeCap`, `StrokeJoin`, `StrokeDash` |
| [gradients](../docs/guide/drawing/gradients.md) | `Gradient`, linear and radial, stops, how a gradient fits a shape |
| [patterns and image fills](../docs/guide/drawing/patterns.md) | `Pattern` and its tile size, tiles anchored at the origin and following the transform, `fill(image)` covering a shape's box, `background(pattern)` and `background(image)`, tint and opacity on them, smoothing and shimmering |
| [shaders](../docs/guide/drawing/shaders.md) | `Shader` and `Pixel` (`position`, `local`, `color`, `sample`), a shader's settings as its fields, shader fills (`canvas.fill`, `Style(fill=)`, `canvas.background`), `image.filter`, `canvas.filter` and clips, the cost and a smaller offscreen canvas |
| [shadows](../docs/guide/drawing/shadows.md) | drop and inset shadows, blur, spread, offset |
| [text](../docs/guide/drawing/text.md) | `canvas.text`, `Font`, `FontWeight`, italic, `Align`, lines, wrapping, measuring text |
| [pixels](../docs/guide/drawing/pixels.md) | `color_at`, `snapshot`, `PixelBuffer`, `image.pixel` |
| [input](../docs/guide/interaction/input.md) | `Input`, read as `app.input`: `is_pressed`/`just_pressed`/`just_released` on any key or button, the readings named after their device (`mouse_position`, `gamepad_left_stick`), the event logs (`keyboard_events()`, `mouse_events()`, `gamepad_events()`, an event's `time`), focus loss, `from_name` and `name`, `label` |
| [keyboard](../docs/guide/interaction/keyboard.md) | `Key`, `KeyboardEvent` and its `is_` methods, keys by position and by label (`by_label=True`), modifiers, key bindings (`name`, `from_name`), what the user's keyboard prints on a key (`app.input.label`) |
| [typing](../docs/guide/interaction/typing.md) | `typed_text`, `just_typed`, `enable_text_input`/`disable_text_input`, `TextField` and its focus (`focus`, `clear_focus`), the clipboard |
| [mouse](../docs/guide/interaction/mouse.md) | `Mouse` and the wheel as its buttons (`Mouse.WHEEL_UP`), the mouse's readings (`mouse_position`, `mouse_movement`, `mouse_wheel`, `mouse_press_position`), `MouseEvent` and its `is_` methods (the pointer's whole path), picking under the pointer, `lock_mouse`/`unlock_mouse`, `Cursor` |
| [gamepads](../docs/guide/interaction/gamepads.md) | `Gamepad`, the `gamepad_` readings by `player=`, every pad as one with `player=None`, players and connecting (`gamepad_players()`), `GamepadEvent` and its `is_` methods, `GamepadAxis`, sticks (`gamepad_stick(Stick.LEFT)`) and their dead zone, triggers, rumble |
| [actions](../docs/guide/interaction/actions.md) | `Action` and `Binding`: `app.input.bind`/`unbind` with `player=`, reading an action (`just_typed` repeats while held), a shortcut without an action (`just_pressed(Binding(...))`), axes and vectors (`bind_axis`/`axis`, `bind_vector`/`vector`, `Stick`, `GamepadAxis`), the built-in actions (`Action.FULLSCREEN`, `Action.QUIT`, and the `UI_` ones a `UI` navigates by), shortcuts with modifiers and the most specific binding winning, a never-bound name stopping, saving and showing the controls (`Binding.name`/`from_name`, `bindings` with `direction=`, `label`), each player's actions |
| [widgets](../docs/guide/ui/widgets.md) | the `ui` package: widgets as values (`Button` and its styles `Button.FILLED` … `Button.TEXT`, `Checkbox`, `Switch`, `ChoiceGroup`, `Tabs`, `Slider`, `ProgressBar`, `NumberField`, `Dropdown`, `Label`, `Picture` and its `Scaling` and `alignment`, `Panel`), turning widgets with a turned `rect`, tooltips with `ui.set_tooltip` and switching them off with `ui.disable_tooltips`, the cursor over widgets and `ui.disable_cursors`, tab pages with `ui.add(page, tabs, page=i)`, `update` then `canvas.draw`, `just_pressed`/`is_pressed`/`just_clicked`/`just_changed`, the `UI` tree with `add`, `WidgetHandle`, `ui[handle]`, and `ui.get`, screen or world by `canvas.overlay()`, laying out with `Column`, `Row`, and `Space`, panels and scroll areas stacking their widgets as a column does, `grow`, `width`, `height`, and `align` on `ui.add`, cross-axis `align`, `Panel(orientation=, padding=, gap=, align=)` and `Orientation`, a `rect` measured from what it is added to, placing by hand, moving a widget with `ui.place` or by setting its `rect`, scrolling with `ScrollArea` and `ui.scroll_to`, drawing your own things among widgets, disabled widgets with `ui.disable`/`ui.enable` and `ui.set_enabled`, hiding and removing widgets with `ui.hide`/`ui.show`, `ui.set_visible`, and `ui.remove`, widgets in a program running `FrameMode.ON_DEMAND` |
| [focus and navigation](../docs/guide/ui/focus.md) | focus in a `UI`, the `UI_` actions its keys and buttons are, `ui.focus`/`clear_focus`/`is_focused`, Tab and keys on widgets, gamepad navigation, focus rings, `wants_keyboard`/`wants_mouse`, several `UI`s |
| [themes and styling](../docs/guide/ui/themes.md) | `ColorScheme` and its roles, `canvas.set_color_scheme` and `ui.set_color_scheme`, `ColorRole` in a widget's style, `ColorScheme.from_seed`, the `UI`'s settings (`corner_radius`, `spacing`, `control_height`, `state_layers`, `focus_ring`), styling a widget with `Style` (one keyword per part, each part a shape), `ui.set_style` for every widget of a kind, panels |
| [time](../docs/guide/motion/time.md) | `app.time` and moving by `delta`, frames and the frame rate, running frames only when something happens (`FrameMode`, `app.time.set_frame_mode`, `request_frame`, `is_redraw_needed`, drawing only on a change and a frame that draws nothing keeping the last image in `ON_DEMAND` only), the time scale and pause, `Clock`, `DateTime` |
| [tweens](../docs/guide/motion/tweens.md) | `Tween` |
| [animations](../docs/guide/motion/animations.md) | `Animation` and `Animator` |
| [shapes](../docs/guide/geometry/shapes.md) | the shapes (`Rectangle` … `Polygon`), `Shape` (closed outlines with holes, built as `Path(...).close()` and `add`, `FillRule`, `Shape(shape)`), combining two shapes into a `Shape` (`merge`, `xor`, `subtract`, `clip`), cutting a shape in two along a curve (`cut`), moving, turning, and scaling a shape (`move_by`, `move_to`, `rotate`, `scale`, `about=`, `center`), a turned `Rectangle` or `Ellipse` (`rotation=`), `corner_radius`, cutting a `Rectangle` with `inset`, `rows`, and `columns`, the `Geometry` and `Region` traits |
| [curves](../docs/guide/geometry/curves.md) | `Line`, `Arc`, `Bezier`, `Spline`, `Path` (an open line of pieces, `close()`), the `Curve` trait, sampling along a curve, a curve's `center` and turning and scaling it |
| [collisions](../docs/guide/geometry/collisions.md) | `intersects`/`contains`, their accuracy, `closest_point` |
| [images](../docs/guide/media/images.md) | `Image`, `canvas.image`, filters (`blur`, `gray`, `invert`, `threshold`, `posterize`, `erode`, `dilate`, `edges`, and `filter` with a `Shader`), `crop`, `mask`, `blend`, offscreen canvases, `image.save` |
| [drawings](../docs/guide/media/drawings.md) | `Drawing`: loading SVG files, `canvas.draw(drawing, position, width=)`, the view box centred with y up, each shape's own style, `shapes()`, `drawing["id"]`, `contains`, moving one, what of SVG is read (shapes, groups, transforms, strokes, gradients, `<style>` rules) and what is left out |
| [audio](../docs/guide/media/audio.md) | `Sound`, `Audio`, and `Playback`: loading, making from samples, and playing sounds, stale playbacks, volume and speed, pausing |
| [synthesis](../docs/guide/media/synthesis.md) | `Oscillator`, `Envelope`, `Filter`, and `Synth`, `Sound.synthesize`, playing a synth live and `release`, `set_frequency`/`set_oscillator`/`set_filter` and their glide, the audio clock (`audio.time()`, `at=`) and sequencing |
| [sound analysis](../docs/guide/media/sound-analysis.md) | `audio.level()` and `audio.spectrum(bands=)`, of everything playing or of one playback, their smoothing (`set_smoothing`), the bands and decibels, `Microphone` |
| [capture](../docs/guide/media/capture.md) | `save_image`, `save_screenshot`, recording GIFs, saving or recording part of the screen with a `Rectangle`, naming the files |
| [files](../docs/guide/data/files.md) | the `files` package: `load_text` and `save_text`, `list_folder`, `make_folder`, `path_exists`, `save_path` and the save folder, numbering files with `numbered_path`, atomic saves, file paths and `source_path` |
| [tables](../docs/guide/data/tables.md) | `Table` and `TableRow` (CSV/TSV): reading, saving, finding, counting, and removing rows and columns |
| [json](../docs/guide/data/json.md) | `JSON`: reading, asking what kind of value one is, editing, building a document, missing fields |
| [xml](../docs/guide/data/xml.md) | `XML`: attributes and child elements, `find_all`, text and mixed content, what a file may hold, building and saving a document |
| [angles](../docs/guide/math/angles.md) | radians, `PI`/`TAU`, `sin`/`cos`, `Point.angle_to`, `Vector.angle`, and `atan2`, `degrees`/`radians` |
| [transforms](../docs/guide/math/transforms.md) | `Transform`, `canvas.translate`/`rotate`/`scale`, `with canvas.transform()`, `@`, `apply`, `inverse`, and `Matrix` |
| [interpolation](../docs/guide/math/interpolation.md) | `lerp`, `inverse_lerp`, `map`, `clamp`, `smoothstep`, `wrap`, and the other scalar helpers, and the maths functions (`sqrt`, `floor`/`ceiling`, `exp`, `log` and its `base`, `is_nan`/`is_infinite`/`is_finite`) |
| [easing](../docs/guide/math/easing.md) | `Easing`/`ease` |
| [random numbers](../docs/guide/math/random-numbers.md) | `Random`: numbers, `bool(chance)`, `choice`, `shuffle`, `direction`, `gaussian` and the bell curve, seeds |
| [noise](../docs/guide/math/noise.md) | `Noise` |

The maths pages explain each topic from the beginning, for readers who haven't met it before,
assuming only basic school maths; keep them so.

A task often spans several (a shadow on a clipped shape is style and drawing); read each it touches,
and when unsure whether one applies, read it.
