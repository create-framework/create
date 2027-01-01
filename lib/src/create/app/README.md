# `create.app` internals

`create.app` runs a program: the windowed, GPU, and headless loops, the `App` they own, and the
program reads, and how window events become input readings. This page is for working on the package:
the [user guide](../../../../docs/guide/README.md) covers using it,
[ARCHITECTURE.md](../../../ARCHITECTURE.md) where it sits and the layering rules, and
[../drawing/README.md](../drawing/README.md) the drawing package.

## Files

| File | Role |
|---|---|
| `run.mojo`, `_run_gpu.mojo` | `run`, which hands the program to the compiled library, and the windowed loops it runs there (`_run`): CPU, and GPU (`RenderBackend.GPU`, or `AUTO` where a graphics card draws); with `headless` set, `_run` runs the headless loop instead |
| `run_settings.mojo` | `RunSettings`, `run`'s settings as a value, and `from_arguments`, which reads them from the command line; `_more`, the frame limit every loop checks |
| `headless.mojo`, `headless_run.mojo` | `run_headless`, the same way, and `HeadlessRun`, which steps a run from the program's side |
| `_headless_loop.mojo`, `_headless_gpu.mojo` | `_HeadlessLoop`, a run without a window and how it runs a frame, over an owned buffer on the CPU or a renderer without a window on the GPU |
| `_title.mojo` | `_title_of`, the title of a run given none: the program's struct in words |
| `_driver.mojo` | `_Driver`, the program's `__init__` and `update` as C callbacks for the library's loops, and the layout of its state in a build for reloading; `_Host[P]`, which keeps the program; `_RunSettings`, the arguments passed across: a `RunSettings`, the title and `run_headless`'s `window_size` |
| `_step.mojo` | `first_step` (frame 1: `__init__` through the driver, then the frame's body on the same canvas, keeping the style `__init__` left as every frame's starting style and resetting the transforms between them) and `step`, every later frame; both run `_frame`, the frame's body, which reads the actions (`app.input._read_actions`) before `update` and acts on the built-in ones (`app._apply_builtin_actions`: full screen, quit) after it, from every player's map, unless text is being typed or a widget used the key (`app.input._use_keys`); it notes whether `update` drew anything (`Canvas._drew`) in the state's `drew` |
| `_window_loop.mojo` | Shared by both windowed loops over `NativeWindow`: `_wait_if_idle` (the on-demand wait, before the events), `_ShownFrame` (whether the last image fits the frame), `_has_size` (whether the window has its real size, before frame 1), `_apply_window_dials` (title, resizable, cursor; sent before presenting), `_apply_window_mode` and `_apply_window_size` (after presenting), `_read_window_state` (the focus, whether the window is minimised, and its size, after the events), `_finish_frame` (rumble, frame-rate cap, holding a frame that didn't wait for the display to its rate) |
| `_reload.mojo`, `_kept_window.mojo`, `_launcher.mojo` | Reloading a program: whether a newer build of it is announced, and going on in its code with the program's state (`_goes_on`); the window one run leaves open for the next; and the loop that runs each build from its library |
| `_layout.mojo` | `_Layout`, how the types a program's state reaches are laid out, described as the program compiles; `difference` names a type that two builds lay out differently, and `unknown` a field whose type can't be compared |
| `window_mode.mojo`, `cursor.mojo` | The settings' enums: `WindowMode`, `Cursor` |
| `_events.mojo` | `apply_events`: the one `Event` fold, into `app.input`, through its per-event methods (`_key_down`, `_mouse_move`, …) and the gamepads' slots |
| `app.mojo` | The run state the loop owns and the program reads: `App`. Its `window` is `Window`, its `time` is `create.time`'s `Time`, and its `input`, which holds the devices and the input settings, is `create.input`'s `Input` |
| `window.mojo` | `Window`: the window's settings (design size, autoscale, pixel density, title, size, resizing, mode, cursor, letterbox colour), what the user did to it (focus, minimising, closing), `close()`, the cursor request a `UI` makes, the display's measured density, and the frame size it gives, and `_set_viewport`, which maps the design onto a frame |

## Rules

**The loops run in the compiled library,** not in the program (see [The compiled
library](../../../ARCHITECTURE.md#the-compiled-library)). `run[P]` and `run_headless[P]` are the
only generic parts: each builds a `_Host[P]` and a `_Driver` over it and calls the library's
`create_run` or `create_run_headless`. Everything below that is non-generic and reached only from
those entry points, so a program compiles none of it. The loops call `driver.build` and
`driver.update` where they called `P(app, canvas)` and `program.update`; an error either raises
comes back as its message and is raised again on the library's side, and then again on the
program's.

Every loop runs frame 1 through `first_step` and every later frame through `step`, and both windowed
loops fold events through `apply_events`, so they cannot drift in what a frame is or how input is
read. Loops differ only in how a frame starts (events and a clock, or a counter) and where the
pixels go.

**Order at startup:**

1. Seed `App` from `run`'s arguments.
2. Derive the viewport (`_wait_for_dimensions`, or `_set_viewport` headless).
3. Run `first_step`: `__init__`, then frame 1's `update` on the same canvas, under that mapping,
   with `app._count_frame()` and no clock tick, so the first `update`'s `delta` is 0.
4. Present frame 1, start the clock, and enter the loop.

**`RenderBackend.AUTO` is resolved before step 1.** `_run` calls `run_gpu_on_hardware`, which opens
the window, builds its `GPURenderer`, has it show frames in the window (`GPURenderer.show_in`), and
makes the target the first frame is drawn into (`GPURenderer.prepare`), at the window's size. If any
of them fails, or the graphics device's name is that of a driver that draws on the CPU
(`is_software_renderer` in `drawing/_gpu.mojo`), it closes the window and returns `False`, and
`_run` goes on into the CPU loop. The program isn't built until `first_step`, so it is built once
either way. Once it is, an error raises rather than falling back: the program has started. The
window is the run's real one rather than a hidden one opened to ask, so only a machine that falls
back opens two, and there the first may show for a moment. The check matters: Mesa's llvmpipe takes
many times as long as the CPU loop on a large, simple frame. The headless loops take `AUTO` as the
CPU. The GPU loops set `app.window._backend`, which `app.window.backend()` reads, before `__init__`.

Headless loops re-derive the viewport at the top of every frame, as the windowed ones do.

**Window dials** such as the title, resizability, cursor, mouse lock, text input, and window mode
are sent only when they changed. `_AppliedWindow` remembers what the window was last told. It is
seeded before `__init__` runs, from `run`'s arguments and from the state `_SDLWindow` opens a window
in: the default arrow cursor, the pointer free, and text input off. So a dial that `__init__` sets
is sent with frame 1. Title, resizability, cursor, pointer lock, and text input go before
presenting, so they show with their frame; the mode goes after, since the frame just presented was
laid out for the old size. `set_mode` in `_platform` leaves the current mode before entering the
next; restore and maximize are requests a window manager may refuse, so they never raise.

**A window size is sent once for each `set_size`,** by comparing the count of calls against
`_AppliedWindow`'s, rather than when the size differs: the user can resize the window too, and the
program can then ask for the same size again. It goes after the mode, so a program that leaves full
screen and sets a size in one frame gets both. SDL ignores a size asked of a fullscreen or maximized
window, whoever made it so, so `_apply_window_size` keeps the request until `is_size_fixed()` is
false. `app.window.size()` is read from the window after every frame's events.

**The run's last frame can tell that it is the last.** `apply_events` sets `app.window._closing` on
SDL's quit event, before `update`. `Action.QUIT` is acted on only after `update`, since a widget may
use the key there, so it sets `_quitting`, and `Window._start_frame` makes the next frame the
closing one. `_wait_if_idle` doesn't wait before it.

**Cursors** map from `Cursor` to `_platform`'s `SYSTEM_CURSOR_*` ids in `_system_cursor`, so no SDL
name reaches `app`. `HIDDEN` is `show_cursor(False)` and sets no shape; leaving it shows the cursor
before setting the new one. `_SDLWindow` creates each system cursor on first use and keeps it (SDL
shows a cursor without holding it), freeing them before the window in `__deinit__`. A driver without
cursors (dummy, offscreen) refuses them, which never raises. SDL's cursor belongs to the process,
not to a window, but a run has one window, so the two are the same.

**The cursor shown** is `app._shown_cursor()`: the one a `UI` asked for with
`app.window._request_cursor` this frame, unless the program's own is `HIDDEN` or the mouse is
locked, and the program's own otherwise. A request is cleared when the next frame starts
(`Window._start_frame`), so it lapses by itself, and `app.window.cursor()` always reads back the
program's own.

**Text input** works the same way: the window takes typed text when `app.input._takes_text_input()`,
that is, when the program switched it on or a widget with focus called `_request_text_input` this
frame. A text field asks every frame it has focus, so text input goes back to the program's setting
by itself once focus moves on, and `app.input.is_text_input_enabled()` reads the program's own.

The loop owns one `App` for the whole run and writes the frame's readings into it: before each
`step`, `app._advance_frame` ticks the clock (under the time scale and pause) and counts the frame,
and `apply_events` writes into the devices. There is no separate input state or clock in a loop, and
`step` takes only `(program, app, state)`. Each tick, and a new `App`, publishes `time.elapsed` and
`real_elapsed` to `time`'s process-wide run clock (`_run_clock`), which `Animator` and `Tween` read
instead of being ticked. Every frame's `Canvas` comes from `app._new_canvas(state^)` and every remap
from `app.window._set_viewport`, so the settings that map the design onto the window reach `drawing`
in one place.

**Every loop lends the backend the window's last frame before `step`**, so a read or a save made
with the autoclear off starts from it: the CPU loops with `Backend.lend_window` (the window's or the
headless buffer's pixels, which hold the last frame until it is presented), the GPU loops with
`Backend.lend_renderer` (the renderer, whose frame target holds it). Presenting takes it back. Frame
1 lends nothing, since no frame came before it. After its last frame, every loop finishes a
recording still running and raises a recording's failure no call reported (see
[../drawing/README.md](../drawing/README.md#captures)).

`apply_events` keeps only what needs the loop: mapping pointer positions into screen space. Every
write to a device goes through one of `Input`'s `_`-prefixed methods (`_key_down`,
`_mouse_button_down`, `_gamepads._axis_moved`, …), which own the bookkeeping: auto-repeat, edges,
and slots. `Input` keeps the readings a program reads as fields (`mouse_position`, `typed_text`, …)
and hands each event on to its private per-device state (`_KeyboardState`, `_MouseState`,
`_GamepadState`), which holds what is held, the edges, and the events. `app._new_input_frame()`
clears every device's edges at the top of a frame, windowed and headless alike. `FocusLost` releases
everything held (`app.input._release_held()`): SDL sends a window nothing for keys and buttons let
go while it is unfocused. Pointer positions and the wheel stay `Float64` from SDL to `Input`: a
HiDPI display reports fractional logical positions, a trackpad fractional notches, and a frame's
wheel events add up. `mouse_movement` is SDL's relative motion, mapped like a position (scaled, y
flipped) by mapping both of its ends, and it adds up the same way. It keeps counting under
`SDL_SetWindowRelativeMouseMode`, which `app.input.lock_mouse()` requests.

SDL's dummy driver (the window tests') hides, shows, and refocuses every window a process opens on
its own, so window tests read events through `events_without_focus` in
`lib/tests/platform/_raw_event.mojo`.

**Gamepads are opened in `_platform`, read in `input`.** SDL sends no axis or button events for a
pad until it is opened, so `_SDLWindow.events()`, the one event pump both windows own, tries
`translate_gamepad_device` before `translate_event`. That opens a pad when it is added (reading its
name, which needs the open pad) and closes it when it is removed; a pad that fails to open is never
announced. `apply_events` only assigns slots by SDL's id. The gamepad subsystem is best-effort:
`SDL.init_subsystems` raises only if video fails, and a refused gamepad subsystem just means no
gamepad events.

**The clipboard is mirrored, not queried.** `Input` keeps the clipboard's text so a program reads it
with no window in reach: the windowed loops seed it from `win.clipboard()` before `__init__`, and
`_SDLWindow.events()` reads the new text on `SDL_EVENT_CLIPBOARD_UPDATE` into a `ClipboardChanged`
event. `app.input.set_clipboard(text)` counts its writes, and `_apply_window_dials` sends each one
once, by comparing the count against `_AppliedWindow`'s, as it compares a dial's value. A headless
run's clipboard is the mirror alone.

**Each device also keeps its events in order.** Beside its sets, `_KeyboardState` records each
press, repeat, release, and text as a `KeyboardEvent` (with the modifiers then held, the key its
label names as its `_label`, and its `time`), cleared with the edges, which is what
`input.keyboard_events()` returns and what a `text_field`'s editing (`ui`'s `_TextBuffer`) replays;
`_MouseState` records each move, press, release, and scroll as a `MouseEvent`, with the pointer's
position then, the same way, and each `_GamepadState` each press, release, and axis move as a
`GamepadEvent`, an unplugged pad's releases included. An event's `time` is its SDL timestamp on the
`real_elapsed` clock, `app.time._seconds_at(timestamp)`, so `apply_events` passes it to each
device's `_` method, and `FocusLost`'s to the releases `_release_held` adds.

**A key has a position and a label.** SDL gives each press a scancode, its `Key`, and a keycode, the
character the layout puts on it. `Key._labelled` turns the keycode into the `Key` a US layout labels
so, once, as the key goes down, so matching by label compares two `Key`s as matching by position
does. `_KeyLabels` keeps the label of each held key until it comes up.

**`FrameMode.ON_DEMAND` waits before a frame, not after it.** At the top of each windowed frame,
`_wait_if_idle` asks `app.time._wake_time(every_frame)` what the last frame asked for. `None` means
run at once: the mode isn't `ON_DEMAND`, the program called `request_frame()`, the loop runs every
frame anyway (`every_frame`: a recording runs, or `frames` limits the run, which a wait for an event
could hold up for ever), the program changed the design size, autoscale, or density during the frame
(`Window._needs_remap`), which the next frame applies, or the program quit. Otherwise it is the
earliest time a `_request_frame_at` named, on the `real_elapsed` clock, or infinity for none, and
the loop blocks in `win.wait_events(timeout_ms)` until then or an event (`SDL_WaitEventTimeout`,
which leaves the event for `events()`). The nanoseconds it waited go to `_advance_frame`, and
`Time._tick` leaves them out of scaled time only, so event times, the caret's blink, and the wake-up
times all stay on the wall clock. The requests are cleared by `_count_frame`, as each frame starts,
so a `UI` asks again every frame it needs one.

**A frame that drew nothing keeps the last image.** `step` sets `state.drew` from `Canvas._drew()`:
whether `recorded` moved since the canvas opened (`CommandBuffer.opened_at`). When
`app.time._keeps_last_image(drew, recording)` holds (`ON_DEMAND`, nothing drawn, no redraw needed,
no recording), the loop calls `Backend._keep_last_frame()`, which drops the commands without
replaying them, and skips presenting. The CPU loop's pixel buffer and the GPU renderer's frame
target outlive the frame, so when the window was exposed this frame (`app.window._exposed`, from an
`Exposed` event), presenting the emptied frame shows the kept image again. `_ShownFrame` holds the
viewport of the last frame presented; a frame whose viewport differs sets `app.time._redraw_needed`,
which `is_redraw_needed()` reads in `ON_DEMAND`, and is never kept.

**A program without an `update` is a still picture.** `Program.update`'s default only sets
`state.still`, so a program compiles nothing for it, and `_frame` hands the rest to `_still_frame`.
At frame 1 that keeps the commands `__init__` recorded (`Backend.keep_picture`), and sets
`app.time._still`, which makes the loop wait and keep the last image as `ON_DEMAND` does, while
`frame_mode()` still reads the program's own. A design size, autoscale, or density set in `__init__`
applies from frame 2, which the loop then runs at once (`Window._needs_remap`). A later frame that
has to be presented, after a resize, in a recording, or in a headless run
(`app.time._presents_every_frame`), records the picture again (`Backend.record_picture`), with each
command's transform moved to the window's new mapping, and its curved shapes flattened again. Both
replays and every capture then see an ordinary frame. The picture always opens with a clear, since
each frame of it is the whole picture.

**A frame that doesn't wait for the display is held to its rate.** Presenting waits for the display
(vsync), which is what paces a frame, so a kept frame, which presents nothing, would otherwise end
at once. A stream of events, such as a fast mouse's, would then run hundreds of frames a second.
`_finish_frame` is told whether the frame went unpaced, and `_frame_rate_cap` holds a kept frame to
the display's refresh rate (`win.refresh_rate()`, from `SDL_GetCurrentDisplayMode`), or to
`max_frame_rate` when that is tighter, through the same `_FramePacer`. A window that takes no frame,
as a minimised one may not, doesn't wait for the display either: `GPURenderer.present` returns
`False`, and the GPU loop holds that frame to the same rate.

**A frame the window refused is still to be shown.** A program may never draw another, so the GPU
loop remembers the refusal (`refused`), and a later frame that keeps the last image presents it
again. While the program waits, no frame runs, and nothing says when a window takes frames again, so
`_wait_until_shown` tries every 100 ms.

**On Wayland, the GPU loop waits for the display itself.** A graphics driver waits until the display
server asks for a frame, and a server asks for none while the window is covered, minimised, or on
another workspace, so the driver would never return and the program would freeze.
`GPUWindow.wait_for_display` waits for the same request (`_platform/_wayland.mojo`), but for 50 ms
at most, before each `present`, and `show_in(window, waits=False)` tells the driver not to wait. A
program whose window is out of sight goes on at about 20 frames a second. SDL does the same for an
OpenGL window, but not for one its GPU API draws in, and its call that acquires a frame without
waiting can wait for the server too. A graphics card that can only show frames by waiting itself
makes `show_in` raise, so `AUTO` draws on the CPU rather than risk the freeze.

**On macOS, SDL doesn't say that a window refused a frame.** It gives out a texture even when Metal
had nothing to draw into. So `GPU.acquire_window_texture` counts a window that is minimised or
covered as refusing, and also one that Metal spent its whole second on (`nextDrawable`). SDL reports
the window as exposed once it is in sight again, which shows the frame.

**Rumble flows the other way.** `app.input.rumble` queues a request addressed by SDL's id; both
windowed loops send the queue after presenting (`_finish_frame`), and `_advance_frame` empties it,
which is also how the headless loop drops it.

**Size the frame from `drawable_size()`, never the window's own size.** A window has three sizes.
`drawable_size()` is in the display's pixels. `window_size()` is in SDL's coordinates, which pointer
positions are in: logical pixels on Wayland and macOS, but the display's pixels on X11.
`logical_size()` is in logical pixels on every platform, since it divides SDL's size by the system's
scale where SDL doesn't apply it. Both loops measure the display's density from the drawable and the
logical size (`app.window._measure_display`), then size the frame from the drawable with
`app.window._frame_size`: the drawable at the density drawn at by default, smaller below it
(`app.window._drawn_density`). The CPU loop resizes its pixel buffer to the frame
(`CPUWindow.resize`), which SDL stretches over the window; the GPU loop draws a frame of that size
(`present_gpu`), which `GPURenderer.present` stretches over the window. Pointer positions are mapped
by the frame's width over `window_size()`'s. Re-read after event processing, since a resize changes
the drawable.

**Take the CPU `Surface` after the buffer is resized**, sized from the window's buffer, never the
viewport: `CPUWindow.resize` reallocates the buffer, and a stale extent defeats every raster loop's
clipping. The result is memory corruption, not a crooked frame.

**The loops wait for the window's size before drawing.** A window manager applies a window's size
and mode some time after SDL asks for them, so a new window first reports the size asked for rather
than its fullscreen or maximized one. `settle` (in `_SDLWindow`) waits with `SDL_SyncWindow`, and on
X11 in fullscreen also until the window covers its display, for at most 250 ms: there GNOME reports
a window fullscreen while it still leaves room for its top bar. Only on X11, since elsewhere a
fullscreen window can rightly stay smaller than the display (below a MacBook's notch).
`_wait_for_dimensions` calls it before frame 1, after the CPU loop's renderer is created, since
creating it recreates the window, and `_apply_window_mode` calls it after each change of mode and
returns how long the switch and the wait took, which the loop passes to the next frame's clock as
waited time, so neither reaches `app.time.delta`. The switch can wait too: on X11, `set_mode` waits
for the title bar before it maximizes a window, for at most a second, or five while the window
manager has the window hidden to add it. Fullscreen can also fire a bogus `(1, 1)` resize first,
which `_wait_for_dimensions` pumps past (`_has_size`). In the other modes, 1 by 1 is a real size. A
size can still settle late (`SDL_SyncWindow` gives up, the 250 ms run out, or an X11 GPU window
leaving fullscreen settles a frame late), so the loop re-reads dimensions every frame.

**A graphics device needs SDL's video running**, from before the `GPURenderer` is built until after
it is gone. `run_gpu` has it from its `GPUWindow`, and `_HeadlessGPU`, which opens no window, from a
`HeadlessVideo`. Both create that first and drop the renderer first, which also lets go of the
window. The renderer is the loop's own, passed to `Backend.present_gpu`; the persistent canvas state
holds no GPU resources.

**A `HeadlessRun` keeps its `_HeadlessLoop` in the library,** by address, since a program that
compiled it would compile the renderer and the replays. The program keeps the `_Host[P]` and the
`_Driver`, and passes the driver with every step. The `App` is read and written in place: giving the
run input calls the same `_` methods of `Input` as `apply_events` does, after clearing the last
frame's edges, which the next `step` then leaves alone (`has_input`).

**The headless GPU loop waits for the graphics card each frame** (`wait_for_idle`). In a window,
waiting for the display keeps the loop from getting ahead of the card. Without one, SDL would keep
the memory of every frame the card hasn't finished.

**Antialiasing is a `Backend` field** (`state._backend[].antialiasing`). The loops seed it from
`run`'s argument, and `canvas.set_antialiasing` changes it. The CPU replay, every pixel read, and
the GPU renderer read it at present. The renderer multisamples in a target of its own (see
[../drawing/README.md](../drawing/README.md)), headless included.

**A run makes way for a newer build of the program.** Under the launcher (see [Reloading a
program](../../../ARCHITECTURE.md#reloading-a-program)), the loops ask `_reload()[].check()` before
each frame, and an idle wait asks every 100 ms. Once another library is announced, `_goes_on`
decides whether the program's state can go on in its code. If so, it puts the new build's callbacks
in the driver, and the loop runs its next frame with them: the `App`, the canvas state, the
renderer, and the program in its `_Host` stay as they are, and the time this took is left out of
scaled time. A build that no longer has an `update` shows it only when it is called, so
`_lost_update` ends the run after that frame, before it is presented. Otherwise it reports the
update. While a build runs or after it failed, `_apply_title` adds that to the title the program
set, each frame and each 100 ms of an idle wait.

When the state can't be kept, the loop ends as if the program had closed, but `_run` puts the window
in `_kept_windows()` rather than drop it. The next build's `run` takes it over with
`_KeptWindow.fit`, which resets what a program can change on a window, sets the new title, and keeps
the size, the place, and the mode, unless `run` is given another mode than before. A `run` given
another backend closes the window and opens its own. The `App`, the canvas state, and the
`GPURenderer` are then always new, so nothing else of the old program reaches the new one.
Ctrl+Shift+R starts the program again while reloading is on: `apply_events` keeps that press from
the program, and has the library that runs started as if it had just been announced. A `run` without
a window makes way too, unless it has a frame limit, and closes the window kept. `run_headless`
never makes way.
