# AGENTS.md: Create

## Read Always

These apply to every task and are imported below:

- [CONTRIBUTING.md](CONTRIBUTING.md): the design ethos, building and testing, the workflow and
  commit messages, and the prose style.
- [ARCHITECTURE.md](ARCHITECTURE.md): the module layout, how a frame runs, the layering rules, and
  imports and public surface.
- From the user guide, [programs](docs/guide/basics/programs.md),
  [coordinates](docs/guide/basics/coordinates.md) and [points and
  vectors](docs/guide/math/points-and-vectors.md): the shape of a program, the centred, y-up
  coordinates every other page assumes, and points and vectors, which the code conventions build on.

@CONTRIBUTING.md

@ARCHITECTURE.md

@docs/guide/basics/programs.md

@docs/guide/basics/coordinates.md

@docs/guide/math/points-and-vectors.md

## Read when relevant

Each part of the repository has a contributing guide of its own. Read the one for the part a task
touches; the `AGENTS.md` in its folder imports it, so it also loads when you work there:

| Read | When the task involves |
|---|---|
| [lib/src/CONTRIBUTING.md](lib/src/CONTRIBUTING.md) | the library's code: its conventions for values, points and vectors, printing, failures and error messages, and Mojo |
| [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) | the documentation site, the user guide, docstrings and the generated API reference |
| [lib/examples/CONTRIBUTING.md](lib/examples/CONTRIBUTING.md) | the examples or the project template |
| [lib/tests/README.md](lib/tests/README.md) | writing or running tests, and how the GPU is covered |

The rest of the [user guide](docs/guide/README.md) describes how the library behaves, which every
change must keep. Before changing, using or answering questions about one of these areas, read its
page:

| Read | When the task involves |
|---|---|
| [mojo](docs/guide/basics/mojo.md) | the Mojo a program needs, explained for newcomers: numbers, `mut`, structs, `Optional`, `raises`/`try`, `^`, `ref` |
| [coming from processing](docs/guide/basics/coming-from-processing.md) | how Create differs from Processing, or a Processing call's equivalent |
| [the canvas](docs/guide/drawing/canvas.md) | `canvas.draw` and the shape calls, `Drawable`, the background and autoclear, `clear`, transforms and guards, antialiasing, clipping |
| [style](docs/guide/drawing/style.md) | `Style` as a set of changes and `over`, the defaults, fill and stroke switches, `canvas.style(...)`, corner radius as style, colours by role (`ColorRole`, `canvas.set_colors`), tint, opacity, blend modes |
| [colours](docs/guide/drawing/colours.md) | `Color`: channels and alpha, named colours, hex, HSV, OKLCH, `lerp`, `luminance` |
| [strokes](docs/guide/drawing/strokes.md) | stroke thickness, `StrokeAlign`, `StrokeCap`, `StrokeJoin`, `StrokeDash` |
| [gradients](docs/guide/drawing/gradients.md) | `Gradient`, linear and radial, stops, how a gradient fits a shape |
| [shadows](docs/guide/drawing/shadows.md) | drop and inset shadows, blur, spread, offset |
| [text](docs/guide/drawing/text.md) | `canvas.text`, `Font`, `FontWeight`, italic, `Align`, lines, wrapping, measuring text |
| [pixels](docs/guide/drawing/pixels.md) | `color_at`, `snapshot`, `PixelBuffer`, `image.pixel` |
| [input](docs/guide/interaction/input.md) | what all devices share: `is_down`/`just_pressed`/`just_released`, the event log (`events()`, an event's `time`), focus loss, `from_name` |
| [keyboard](docs/guide/interaction/keyboard.md) | `Key`, `KeyboardEvent` and `KeyboardEventKind`, keys by position, modifiers, key bindings |
| [typing](docs/guide/interaction/typing.md) | `keyboard.text`, `just_typed`, `enable_text_input`/`disable_text_input`, `TextField` and its focus (`focus`, `clear_focus`), the clipboard |
| [mouse](docs/guide/interaction/mouse.md) | `Mouse`, `MouseButton`, `MouseEvent` and `MouseEventKind` (the pointer's whole path), picking under the pointer, `lock_mouse`/`unlock_mouse`, `Cursor` |
| [gamepads](docs/guide/interaction/gamepads.md) | `Gamepad`, `GamepadButton`, `GamepadEvent`, `GamepadEventKind` and `GamepadAxis`, sticks, triggers, rumble |
| [actions](docs/guide/interaction/actions.md) | `Action`, `ActionMap` and `Binding`: `context.actions(player)`, `bind`/`unbind`, reading an action, axes and vectors (`bind_axis`/`axis`, `bind_vector`/`vector`, `Stick`, `GamepadAxis`), the built-in actions (`Action.FULLSCREEN`, `Action.QUIT` and the `UI_` ones a `UI` navigates by), shortcuts with modifiers and the most specific binding winning, a never-bound name stopping, each player's actions |
| [widgets](docs/guide/ui/widgets.md) | the `ui` package: widgets as values (`Button` and its styles `Button.FILLED` … `Button.TEXT`, `Checkbox`, `Switch`, `ChoiceGroup`, `Tabs`, `Slider`, `ProgressBar`, `NumberField`, `Dropdown`, `Label`, `Panel`), turning widgets with a turned `rect`, tooltips with `ui.set_tooltip`, the cursor over widgets and `ui.disable_cursors`, switching pages with `Tabs` and `ui.set_visible`, `update` then `canvas.draw`, `just_pressed`/`is_down`/`just_released`/`just_changed`, the `UI` tree with `add`, `WidgetHandle`, `ui[handle]` and `ui.get`, screen or world by `canvas.overlay()`, laying out with `Column`, `Row` and `Space`, panels and scroll areas stacking their widgets as a column does, `grow`, `width`, `height` and `align` on `ui.add`, cross-axis `align`, `Panel(padding=, gap=, align=)`, a `rect` measured from what it is added to, placing by hand, moving a widget with `ui.place` or by setting its `rect`, scrolling with `ScrollArea` and `ui.scroll_to`, drawing your own things among widgets, disabled widgets with `ui.disable`/`ui.enable` and `ui.set_enabled`, hiding and removing widgets with `ui.hide`/`ui.show`, `ui.set_visible` and `ui.remove`, widgets in a program running `FrameMode.ON_DEMAND` |
| [focus and navigation](docs/guide/ui/focus.md) | focus in a `UI`, the `UI_` actions its keys and buttons are, `ui.focus`/`clear_focus`/`is_focused`, Tab and keys on widgets, gamepad navigation, focus rings, `wants_keyboard`/`wants_mouse`, several `UI`s |
| [themes and styling](docs/guide/ui/themes.md) | `ColorScheme` and its roles, `canvas.set_colors` and `ui.set_colors`, `ColorRole` in a widget's style, `ColorScheme.from_seed`, the `UI`'s settings (`corner_radius`, `spacing`, `control_height`, `state_layers`, `focus_ring`), styling a widget with `Style` (one keyword per part, each part a shape), `ui.set_style` for every widget of a kind, panels |
| [time](docs/guide/motion/time.md) | `context.time` and moving by `delta`, frames and the frame rate, running frames only when something happens (`FrameMode`, `context.set_frame_mode`, `request_frame`, `is_redraw_needed`, drawing only on a change and a frame that draws nothing keeping the last image in `ON_DEMAND` only), the time scale and pause, `Clock`, `DateTime` |
| [tweens](docs/guide/motion/tweens.md) | `Tween` |
| [animations](docs/guide/motion/animations.md) | `Animation` and `Animator` |
| [shapes](docs/guide/geometry/shapes.md) | the shapes (`Rectangle` … `Polygon`), `Shape` (closed outlines with holes, built as `Path(...).close()` and `add`, `FillRule`, `Shape(shape)`), moving, turning and scaling a shape (`move_by`, `move_to`, `rotate`, `scale`, `about=`, `center`), a turned `Rectangle` or `Ellipse` (`rotation=`), `corner_radius`, cutting a `Rectangle` with `inset`, `rows` and `columns`, the `Geometry` and `Region` traits |
| [curves](docs/guide/geometry/curves.md) | `Line`, `Arc`, `Bezier`, `Spline`, `Path` (an open line of pieces, `close()`), the `Curve` trait, sampling along a curve, a curve's `center` and turning and scaling it |
| [collisions](docs/guide/geometry/collisions.md) | `overlaps`/`contains`/`intersects`, their accuracy, `closest_point` |
| [images](docs/guide/media/images.md) | `Image`, `canvas.image`, offscreen canvases |
| [audio](docs/guide/media/audio.md) | `Sound`, `Audio` and `Playback`: loading, synthesizing and playing sounds |
| [capture](docs/guide/media/capture.md) | `save_image`, `save_screenshot`, recording GIFs, naming the files with `FileNaming` |
| [files](docs/guide/data/files.md) | the `files` package: `load_text` and `save_text`, `list_folder`, `make_folder`, `path_exists`, `save_path` and the save folder, atomic saves, file paths and `source_path` |
| [tables](docs/guide/data/tables.md) | `Table` and `TableRow` (CSV/TSV): reading, saving, finding, counting and removing rows and columns |
| [json](docs/guide/data/json.md) | `JSON`, `JSONKind`: reading, editing, building a document, missing fields |
| [angles](docs/guide/math/angles.md) | radians, `PI`/`TAU`, `sin`/`cos`/`atan2`, `degrees`/`radians` |
| [transforms](docs/guide/math/transforms.md) | `Transform`, `canvas.translate`/`rotate`/`scale`, `with canvas.transform()`, `@`, `apply`, `inverse`, and `Matrix` |
| [interpolation](docs/guide/math/interpolation.md) | `lerp`, `inverse_lerp`, `map`, `clamp`, `smoothstep`, `wrap` and the other scalar helpers |
| [easing](docs/guide/math/easing.md) | `Easing`/`ease` |
| [random numbers](docs/guide/math/random-numbers.md) | `Random`: numbers, `bool(chance)`, `choice`, `shuffle`, `direction`, `gaussian` and the bell curve, seeds |
| [noise](docs/guide/math/noise.md) | `Noise` |

The maths pages explain each topic from the beginning, for readers who haven't met it before,
assuming only basic school maths; keep them so.

A task often spans several (a shadow on a clipped shape is style and drawing); read each it touches,
and when unsure whether one applies, read it.

The release procedure is described in [RELEASING.md](RELEASING.md).

## As an agent

- **Judge an idea on its merits.** When discussing a design or an idea, don't count breaking
  changes, doc churn, or rewriting examples and tests as costs; CONTRIBUTING.md's "Early
  development" says why. If an idea is worse for other reasons, say so.
- Leave merging to the user unless they ask for it.
- **Follow the templates when opening an issue or a pull request.** GitHub's web page offers them,
  but `gh` doesn't. Write an issue from the matching form in
  [.github/ISSUE_TEMPLATE/](.github/ISSUE_TEMPLATE/) (a bug, a feature, an enhancement of something
  that exists, a performance problem or the documentation): each of the form's fields as a heading,
  and the form's label. Write a pull request's description from
  [.github/pull_request_template.md](.github/pull_request_template.md), with the checklist items
  that don't apply deleted. `gh pr create --fill` skips the template, so pass the body with
  `--body`.
- Run only the tests a change can reach (`pixi run test render`); CI runs the whole suite.
- **Run `pixi run lint` before committing**, and fix what it finds rather than working around it.
  Never add a `lint: allow` escape without the user's agreement: an escape says a convention doesn't
  fit, which is the user's call. The lint covers only what can be checked mechanically, so a change
  that passes it still has to follow the guides' rules that need judgement.
- Write Mojo with the `mojo-syntax` skill
  ([.agents/skills/mojo-syntax/](.agents/skills/mojo-syntax/SKILL.md)): Create is on Mojo 1.2, and
  much of what you know about Mojo is older.
