# API reference

This is the complete API reference for Create, one page per subpackage. How importing works is described in the [Imports](../guide/basics/mojo.md#imports) page in the user guide.

## [`create.app`](app/README.md)

The run: the `Program` trait, `run`, and `run_headless`, the run's state (`App` and its `Window`) and its settings (`RunSettings`, `WindowMode`, `Cursor`).

- **Types:** [`App`](app/app.md), [`Window`](app/window.md), [`WindowMode`](app/windowmode.md), [`Cursor`](app/cursor.md), [`RunSettings`](app/runsettings.md)
- **Traits:** [`Program`](app/program.md)
- **Functions:** [`run`](app/run.md), [`run_headless`](app/run_headless.md)

## [`create.input`](input/README.md)

The run's input, `Input`, which `App` holds: every key, mouse button, gamepad button, and action, read with one call whatever the device, the devices' readings, and the input settings. Beside it, the `Key`, `Mouse`, and `Gamepad` presses are read with, the events each device keeps in the order they came (`KeyboardEvent`, `MouseEvent`, `GamepadEvent`), and what actions are bound with: `Action`, `Binding`, `GamepadAxis`, and `Stick`.

- **Types:** [`Input`](input/input.md), [`KeyboardEvent`](input/keyboardevent.md), [`Key`](input/key.md), [`MouseEvent`](input/mouseevent.md), [`Mouse`](input/mouse.md), [`GamepadAxis`](input/gamepadaxis.md), [`GamepadEvent`](input/gamepadevent.md), [`Gamepad`](input/gamepad.md), [`Action`](input/action.md), [`Binding`](input/binding.md), [`Stick`](input/stick.md)

## [`create.math`](math/README.md)

Maths: `Point`, `Vector`, `Transform` and `Matrix`, `Random` and `Noise`, `Number` and `OptionalNumber`, the easing curves, scalar helpers, `PI` and `TAU`, and the common maths functions, such as `sin` and `sqrt`.

- **Types:** [`Easing`](math/easing.md), [`Point`](math/point.md), [`Point32`](math/point32.md), [`Number`](math/number.md), [`Number32`](math/number32.md), [`OptionalNumber`](math/optionalnumber.md), [`OptionalNumber32`](math/optionalnumber32.md), [`Vector`](math/vector.md), [`Vector32`](math/vector32.md), [`Transform`](math/transform.md), [`Matrix`](math/matrix.md), [`Random`](math/random.md), [`Noise`](math/noise.md)
- **Functions:** [`lerp`](math/lerp.md), [`map`](math/map.md), [`inverse_lerp`](math/inverse_lerp.md), [`smoothstep`](math/smoothstep.md), [`sign`](math/sign.md), [`fractional_part`](math/fractional_part.md), [`wrap`](math/wrap.md), [`degrees`](math/degrees.md), [`radians`](math/radians.md), [`sin`](math/sin.md), [`cos`](math/cos.md), [`tan`](math/tan.md), [`asin`](math/asin.md), [`acos`](math/acos.md), [`atan2`](math/atan2.md), [`sqrt`](math/sqrt.md), [`exp`](math/exp.md), [`log`](math/log.md), [`floor`](math/floor.md), [`ceiling`](math/ceiling.md), [`clamp`](math/clamp.md), [`is_nan`](math/is_nan.md), [`is_infinite`](math/is_infinite.md), [`is_finite`](math/is_finite.md), [`ease`](math/ease.md), [`identity`](math/identity.md), [`inverse`](math/inverse.md)
- **Constants:** [`PI`](math/README.md#pi), [`TAU`](math/README.md#tau)

## [`create.time`](time/README.md)

Time: the run's frame clock and pacing (`Time`, `FrameMode`), the `Clock` a playhead keeps time by, and the wall clock (`DateTime`).

- **Types:** [`Time`](time/time.md), [`FrameMode`](time/framemode.md), [`Clock`](time/clock.md), [`DateTime`](time/datetime.md)

## [`create.files`](files/README.md)

Files: a program's own files. Loading and saving text (`load_text`, `save_text`), folders (`list_folder`, `make_folder`, `path_exists`), a folder of the player's own for saves and settings (`save_path`), a new number for each file saved (`numbered_path`), and `source_path`, which resolves a path against the calling source file as Create's loaders do.

- **Functions:** [`source_path`](files/source_path.md), [`load_text`](files/load_text.md), [`save_text`](files/save_text.md), [`path_exists`](files/path_exists.md), [`list_folder`](files/list_folder.md), [`make_folder`](files/make_folder.md), [`save_path`](files/save_path.md), [`numbered_path`](files/numbered_path.md)

## [`create.geometry`](geometry/README.md)

Shapes and curves, the traits they share, and the collision tests: `intersects`, between any two of them, and each shape's `contains`. Also `Align`, which point of a box a position names. How they are drawn is `drawing`'s.

- **Types:** [`Rectangle`](geometry/rectangle.md), [`Circle`](geometry/circle.md), [`Ellipse`](geometry/ellipse.md), [`Capsule`](geometry/capsule.md), [`Line`](geometry/line.md), [`Triangle`](geometry/triangle.md), [`Arc`](geometry/arc.md), [`Sector`](geometry/sector.md), [`Polygon`](geometry/polygon.md), [`Path`](geometry/path.md), [`Shape`](geometry/shape.md), [`FillRule`](geometry/fillrule.md), [`Bezier`](geometry/bezier.md), [`Spline`](geometry/spline.md), [`Align`](geometry/align.md)
- **Traits:** [`Curve`](geometry/curve.md), [`Geometry`](geometry/geometry.md), [`Region`](geometry/region.md)

## [`create.color`](color/README.md)

Colours: `Color`, `Color32`, and `BlendMode`, and the colour schemes that name colours by what they are for: `ColorScheme`, `ColorRole`, and `OptionalColor`.

- **Types:** [`Color`](color/color.md), [`Color32`](color/color32.md), [`BlendMode`](color/blendmode.md), [`ColorScheme`](color/colorscheme.md), [`ColorRole`](color/colorrole.md), [`OptionalColor`](color/optionalcolor.md)

## [`create.drawing`](drawing/README.md)

Drawing: `Canvas`, `Drawable`, `Drawing` (vector art from an SVG file), `Text`, `Style`, and the type of its `fill=` keyword (`OptionalFill`), `Gradient` and its `GradientStop`, `Pattern`, `Camera`, and the settings that shape a frame (`Antialiasing`, `Autoscale`, `StrokeCap`, `StrokeJoin`, `StrokeDash`, `StrokeAlign`, `RenderBackend`).

- **Types:** [`RenderBackend`](drawing/renderbackend.md), [`Antialiasing`](drawing/antialiasing.md), [`StrokeAlign`](drawing/strokealign.md), [`StrokeCap`](drawing/strokecap.md), [`StrokeJoin`](drawing/strokejoin.md), [`StrokeDash`](drawing/strokedash.md), [`Autoscale`](drawing/autoscale.md), [`Gradient`](drawing/gradient.md), [`GradientStop`](drawing/gradientstop.md), [`Pattern`](drawing/pattern.md), [`Style`](drawing/style.md), [`OptionalFill`](drawing/optionalfill.md), [`Camera`](drawing/camera.md), [`Canvas`](drawing/canvas.md), [`Text`](drawing/text.md), [`Drawing`](drawing/drawing.md)
- **Traits:** [`Drawable`](drawing/drawable.md)

## [`create.image`](image/README.md)

Images: `Image` and `PixelBuffer`, and `Shader` and `Pixel`, a program's own per-pixel effects.

- **Types:** [`Image`](image/image.md), [`PixelBuffer`](image/pixelbuffer.md), [`Pixel`](image/pixel.md)
- **Traits:** [`Shader`](image/shader.md)

## [`create.animation`](animation/README.md)

Animation: values and sprites that move over time. `Tween` eases a number between two values; `Animation` is a sequence of frames, and `Animator` is one entity's playhead in it. Each keeps time on its own, off the run's clock. The curves themselves, `Easing` and `ease`, are `math`'s.

- **Types:** [`Tween`](animation/tween.md), [`Animation`](animation/animation.md), [`Animator`](animation/animator.md)

## [`create.text`](text/README.md)

Fonts: `Font` and `FontWeight`, with Noto Sans built in.

- **Types:** [`Font`](text/font.md), [`FontWeight`](text/fontweight.md)

## [`create.audio`](audio/README.md)

Sound: `Sound` (the asset), `Audio` (the playback device), `Playback` (one playback), `Microphone` (the recording device), `SoundMeter` (what measures sound), and the parts a sound is synthesised from: `Synth` and its `Oscillator`, `Filter`, and `Envelope`, with `note_frequency` for the pitch.

- **Types:** [`Sound`](audio/sound.md), [`Audio`](audio/audio.md), [`Playback`](audio/playback.md), [`Oscillator`](audio/oscillator.md), [`Synth`](audio/synth.md), [`Envelope`](audio/envelope.md), [`Filter`](audio/filter.md), [`Microphone`](audio/microphone.md)
- **Traits:** [`SoundMeter`](audio/soundmeter.md)
- **Functions:** [`note_frequency`](audio/note_frequency.md)

## [`create.data`](data/README.md)

Data files: `Table` and `TableRow` for CSV and TSV, `JSON`, and `XML`.

- **Types:** [`Table`](data/table.md), [`TableRow`](data/tablerow.md), [`JSON`](data/json.md), [`XML`](data/xml.md)

## [`create.ui`](ui/README.md)

User interface: widgets, such as `Button`, `Slider`, and `TextField`, which a program keeps, updates, and draws with `canvas.draw`; and `UI`, which keeps widgets together and lays them out in `Column`s and `Row`s.

- **Types:** [`UI`](ui/ui.md), [`WidgetHandle`](ui/widgethandle.md), [`StateLayers`](ui/statelayers.md), [`FocusRing`](ui/focusring.md), [`Button`](ui/button.md), [`Checkbox`](ui/checkbox.md), [`Switch`](ui/switch.md), [`ChoiceGroup`](ui/choicegroup.md), [`Tabs`](ui/tabs.md), [`Label`](ui/label.md), [`Picture`](ui/picture.md), [`Scaling`](ui/scaling.md), [`Column`](ui/column.md), [`Row`](ui/row.md), [`Space`](ui/space.md), [`ScrollArea`](ui/scrollarea.md), [`Orientation`](ui/orientation.md), [`Panel`](ui/panel.md), [`Slider`](ui/slider.md), [`ProgressBar`](ui/progressbar.md), [`TextField`](ui/textfield.md), [`NumberField`](ui/numberfield.md), [`Dropdown`](ui/dropdown.md)
- **Traits:** [`Widget`](ui/widget.md), [`Hoverable`](ui/hoverable.md), [`Clickable`](ui/clickable.md)
